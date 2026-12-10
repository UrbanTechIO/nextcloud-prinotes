import 'package:flutter/material.dart';

import '../../../data/remote/api_client.dart';
import '../../../data/remote/server_trust.dart';

/// Tests the connection; when the only problem is a certificate the phone does not know, shows it and asks.
/// Trust remembers that one certificate for this server and tries again.
Future<ConnectionResult> connectAskingTrust(
    BuildContext context, ApiClient api, String serverUrl, String username, String password) async {
  final result = await api.testConnection(serverUrl, username, password);
  final certificate = result.certificate;
  if (certificate == null || !context.mounted) return result;
  if (await _askTrust(context, certificate) != true) return result;
  await api.trustCertificate(certificate.trust);
  return api.testConnection(serverUrl, username, password, trust: certificate.trust);
}

Future<bool?> _askTrust(BuildContext context, ServerCertificate cert) => showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Trust this certificate?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${cert.trust.host} uses a certificate this phone does not know. That is normal for a self-signed '
                'certificate on your own server. If you did not set one up, choose Cancel.'),
            const SizedBox(height: 12),
            Text('Issued to: ${cert.subject}', style: const TextStyle(fontSize: 13)),
            Text('Valid until: ${cert.validUntil}', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            const Text('SHA-256 fingerprint:', style: TextStyle(fontSize: 13)),
            SelectableText(cert.fingerprint, style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Trust')),
        ],
      ),
    );
