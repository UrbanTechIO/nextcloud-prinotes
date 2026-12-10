import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/data/remote/api_client.dart';
import 'package:prinotes/data/remote/server_trust.dart';
import 'package:prinotes/features/auth/presentation/setup_screen.dart';

const _cert = ServerCertificate(
  trust: TrustedCert('cloud.example', 443, 'AA:BB:CC'),
  subject: '/CN=cloud.example',
  validUntil: '2027-01-01',
);

class _Api extends Fake implements ApiClient {
  final List<ConnectionResult> answers;
  final passwords = <String>[];
  final trusted = <TrustedCert>[];
  _Api(this.answers);

  @override
  Future<ConnectionResult> testConnection(String serverUrl, String username, String password, {TrustedCert? trust}) async {
    passwords.add(password);
    return answers.removeAt(0);
  }

  @override
  Future<void> trustCertificate(TrustedCert cert) async => trusted.add(cert);
}

void main() {
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null));

  // the button spins while the dialog is open, so pumpAndSettle would never finish
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> pump(WidgetTester tester, _Api api) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.4;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api)],
      child: const MaterialApp(home: SetupScreen()),
    ));
    await tester.enterText(find.widgetWithText(TextFormField, 'Nextcloud Server URL'), 'https://cloud.example');
    await tester.enterText(find.widgetWithText(TextFormField, 'Username'), 'paul');
    await tester.enterText(find.widgetWithText(TextFormField, 'App Password'), '  app-pass ');
  }

  bool hidden(WidgetTester tester) =>
      tester.widget<EditableText>(find.descendant(of: find.widgetWithText(TextFormField, 'App Password'), matching: find.byType(EditableText))).obscureText;

  testWidgets('the eye shows the app password and hides it again', (tester) async {
    await pump(tester, _Api([]));
    expect(hidden(tester), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(hidden(tester), isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(hidden(tester), isTrue);
  });

  testWidgets('spaces pasted around the password are dropped, and the real reason is shown', (tester) async {
    final api = _Api([const ConnectionResult(problem: ConnectionProblem.wrongPassword)]);
    await pump(tester, api);
    await tester.tap(find.text('Connect & Continue'));
    await settle(tester);
    expect(api.passwords, ['app-pass']);
    expect(find.text(const ConnectionResult(problem: ConnectionProblem.wrongPassword).message), findsOneWidget);
  });

  testWidgets('an unknown certificate is shown first; Cancel trusts nothing', (tester) async {
    final api = _Api([const ConnectionResult(problem: ConnectionProblem.untrustedCertificate, certificate: _cert)]);
    await pump(tester, api);
    await tester.tap(find.text('Connect & Continue'));
    await settle(tester);
    expect(find.text('Trust this certificate?'), findsOneWidget);
    expect(find.textContaining('AA:BB:CC'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(api.trusted, isEmpty);
    expect(api.passwords.length, 1);
    expect(find.text(const ConnectionResult(problem: ConnectionProblem.untrustedCertificate).message), findsOneWidget);
  });

  testWidgets('Trust remembers that certificate and tries again', (tester) async {
    final api = _Api([
      const ConnectionResult(problem: ConnectionProblem.untrustedCertificate, certificate: _cert),
      const ConnectionResult(problem: ConnectionProblem.wrongPassword), // so the screen stays put
    ]);
    await pump(tester, api);
    await tester.tap(find.text('Connect & Continue'));
    await settle(tester);
    await tester.tap(find.text('Trust'));
    await settle(tester);
    expect(api.trusted, [_cert.trust]);
    expect(api.passwords.length, 2);
  });
}
