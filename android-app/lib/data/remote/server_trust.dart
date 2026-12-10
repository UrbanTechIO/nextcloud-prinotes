import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/io.dart';

/// Trusting a self-signed (or own-CA) certificate. Dart's HTTP client ignores certificates installed on the
/// phone, so the app keeps its own: the one certificate the user accepted, for the one server it came from.

/// The certificate the user accepted: which server, and its SHA-256 fingerprint.
class TrustedCert {
  final String host;
  final int port;
  final String fingerprint;
  const TrustedCert(this.host, this.port, this.fingerprint);

  bool isFor(Uri url) => url.host.toLowerCase() == host.toLowerCase() && url.port == port;

  String encode() => '$host|$port|$fingerprint';

  static TrustedCert? decode(String? stored) {
    final parts = stored?.split('|');
    if (parts == null || parts.length != 3) return null;
    final port = int.tryParse(parts[1]);
    return port == null ? null : TrustedCert(parts[0], port, parts[2]);
  }

  @override
  bool operator ==(Object other) =>
      other is TrustedCert && other.host == host && other.port == port && other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(host, port, fingerprint);
}

/// What the user is shown before trusting.
class ServerCertificate {
  final TrustedCert trust;
  final String subject;
  final String validUntil;
  const ServerCertificate({required this.trust, required this.subject, required this.validUntil});

  String get fingerprint => trust.fingerprint;
}

String certFingerprint(X509Certificate cert) =>
    sha256.convert(cert.der).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':').toUpperCase();

/// Reads the certificate a server presents, without sending it anything. Null when there is none to read.
Future<ServerCertificate?> fetchCertificate(Uri url) async {
  try {
    final socket = await SecureSocket.connect(url.host, url.port,
        onBadCertificate: (_) => true, timeout: const Duration(seconds: 10));
    final cert = socket.peerCertificate;
    socket.destroy();
    if (cert == null) return null;
    final end = cert.endValidity;
    return ServerCertificate(
      trust: TrustedCert(url.host.toLowerCase(), url.port, certFingerprint(cert)),
      subject: cert.subject,
      validUntil: '${end.year}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}',
    );
  } catch (_) {
    return null;
  }
}

/// An HTTP adapter that also accepts [trusted] from its own server. A certificate the phone trusts anyway
/// keeps working; any other unknown certificate is refused, as before.
IOHttpClientAdapter trustingAdapter(TrustedCert trusted) => IOHttpClientAdapter(
      createHttpClient: () => HttpClient()
        ..connectionFactory = (url, proxyHost, proxyPort) async {
          if (proxyHost != null) return Socket.startConnect(proxyHost, proxyPort!);
          if (url.scheme != 'https') return Socket.startConnect(url.host, url.port);
          if (!trusted.isFor(url)) return SecureSocket.startConnect(url.host, url.port);
          var unknown = false;
          final task = await SecureSocket.startConnect(url.host, url.port, onBadCertificate: (_) => unknown = true);
          final checked = task.socket.then((socket) {
            final cert = socket.peerCertificate;
            // compared with the server's own certificate, never with one further up its chain
            if (unknown && (cert == null || certFingerprint(cert) != trusted.fingerprint)) {
              socket.destroy();
              throw const HandshakeException('The certificate is not the one that was trusted');
            }
            return socket;
          });
          return ConnectionTask.fromSocket<Socket>(checked, task.cancel);
        },
    );
