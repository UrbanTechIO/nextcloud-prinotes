import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/data/remote/api_client.dart';
import 'package:prinotes/data/remote/server_trust.dart';

/// A self-signed certificate like the ones people make for their own server, written to [dir].
Future<bool> makeCert(Directory dir, String name) async {
  try {
    final r = await Process.run('openssl', [
      'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2',
      '-keyout', '${dir.path}/$name.key', '-out', '${dir.path}/$name.pem',
      '-subj', '/CN=localhost', '-addext', 'subjectAltName=DNS:localhost',
    ], environment: {'MSYS_NO_PATHCONV': '1'});
    return r.exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// A stand-in Nextcloud on https: answers the notebooks call for one app password.
Future<HttpServer> startServer(Directory dir, String cert) async {
  final ctx = SecurityContext()
    ..useCertificateChain('${dir.path}/$cert.pem')
    ..usePrivateKey('${dir.path}/$cert.key');
  final server = await HttpServer.bindSecure('localhost', 0, ctx);
  server.listen((req) {
    final auth = req.headers.value('authorization');
    final right = auth == 'Basic cGF1bDphcHAtcGFzcw=='; // paul:app-pass
    req.response.statusCode = !req.uri.path.startsWith('/nextcloud/') ? 404 : (right ? 200 : 401);
    req.response.headers.contentType = ContentType.json;
    req.response.write('{}');
    req.response.close();
  });
  return server;
}

void main() {
  late Directory dir;
  HttpServer? server;
  var haveOpenssl = false;
  late String url;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('prinotes_tls');
    haveOpenssl = await makeCert(dir, 'mine') && await makeCert(dir, 'other');
    if (!haveOpenssl) return;
    server = await startServer(dir, 'mine');
    url = 'https://localhost:${server!.port}/nextcloud';
  });

  tearDownAll(() async {
    await server?.close(force: true);
    await dir.delete(recursive: true);
  });

  Future<ConnectionResult> connect({TrustedCert? trust, String password = 'app-pass', String? at}) =>
      ApiClient().testConnection(at ?? url, 'paul', password, trust: trust);

  test('a self-signed certificate is reported as such, not as a wrong password', () async {
    if (!haveOpenssl) return markTestSkipped('openssl is not installed');
    final r = await connect();
    expect(r.problem, ConnectionProblem.untrustedCertificate);
    expect(r.certificate, isNotNull);
    expect(r.certificate!.fingerprint, matches(RegExp(r'^([0-9A-F]{2}:){31}[0-9A-F]{2}$')));
    expect(r.certificate!.subject, contains('localhost'));
  });

  test('once that certificate is trusted the app connects', () async {
    if (!haveOpenssl) return markTestSkipped('openssl is not installed');
    final cert = (await connect()).certificate!;
    expect((await connect(trust: cert.trust)).ok, isTrue);
  });

  test('trusting one certificate does not accept a different one', () async {
    if (!haveOpenssl) return markTestSkipped('openssl is not installed');
    final cert = (await connect()).certificate!;
    final impostor = await startServer(dir, 'other');
    addTearDown(() => impostor.close(force: true));
    // same address as the trusted one would have, other certificate
    final trust = TrustedCert('localhost', impostor.port, cert.fingerprint);
    final r = await connect(trust: trust, at: 'https://localhost:${impostor.port}/nextcloud');
    expect(r.problem, ConnectionProblem.untrustedCertificate);
  });

  test('a certificate trusted for one address is not used for another', () async {
    if (!haveOpenssl) return markTestSkipped('openssl is not installed');
    final cert = (await connect()).certificate!;
    final r = await connect(trust: TrustedCert('example.org', 443, cert.fingerprint));
    expect(r.problem, ConnectionProblem.untrustedCertificate);
  });

  test('wrong password, missing app and wrong address are told apart', () async {
    if (!haveOpenssl) return markTestSkipped('openssl is not installed');
    final trust = (await connect()).certificate!.trust;
    expect((await connect(trust: trust, password: 'nope')).problem, ConnectionProblem.wrongPassword);
    expect((await connect(trust: trust, at: 'https://localhost:${server!.port}/other')).problem, ConnectionProblem.appNotFound);
    // (a slow name server can run into the time limit first)
    expect((await connect(at: 'https://no-such-host.invalid')).problem,
        isIn([ConnectionProblem.serverNotFound, ConnectionProblem.timeout]));
    expect((await connect(at: 'https://localhost:1')).problem, ConnectionProblem.unreachable);
  });

  test('sync calls use the stored certificate, and the stored one only', () async {
    if (!haveOpenssl) return markTestSkipped('openssl is not installed');
    final cert = (await connect()).certificate!;
    final stored = {'server_url': url, 'username': 'paul', 'app_password': 'app-pass'};
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // the test binding would otherwise answer every request itself
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async => call.method == 'read' ? stored[(call.arguments as Map)['key']] : null);
    await expectLater(ApiClient().get('/notebooks'), throwsA(anything));
    stored['trusted_cert'] = cert.trust.encode();
    expect(await ApiClient().get('/notebooks'), isA<Map>());
  });

  test('every problem has its own plain message', () {
    final texts = {for (final p in ConnectionProblem.values) ConnectionResult(problem: p).message};
    expect(texts.length, ConnectionProblem.values.length);
  });

  test('a stored trust entry survives writing and reading', () {
    const t = TrustedCert('cloud.example', 8443, 'AB:CD');
    final back = TrustedCert.decode(t.encode())!;
    expect((back.host, back.port, back.fingerprint), ('cloud.example', 8443, 'AB:CD'));
    expect(TrustedCert.decode(null), isNull);
    expect(TrustedCert.decode('rubbish'), isNull);
  });
}
