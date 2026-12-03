import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/settings/presentation/settings_screen.dart';
import 'package:prinotes/features/todo/providers/todo_provider.dart';

void main() {
  setUp(() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['plugins.it_nomads.com/flutter_secure_storage', 'plugins.flutter.io/local_auth', 'dev.fluttercommunity.plus/package_info']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (call) async => call.method == 'getAll' ? <String, String>{} : null);
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('settings are grouped in tabs', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: SettingsScreen())));
    await settle(tester);
    for (final t in ['Account', 'Security', 'Tasks', 'Look', 'About']) {
      expect(find.widgetWithText(Tab, t), findsOneWidget, reason: t);
    }
    expect(find.text('Sign out'), findsOneWidget, reason: 'Account tab first');
    expect(find.text('App lock'), findsNothing);

    await tester.tap(find.widgetWithText(Tab, 'Security'));
    await settle(tester);
    expect(find.text('App lock'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Look'));
    await settle(tester);
    expect(find.text('Light / dark mode'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'About'));
    await settle(tester);
    expect(find.text('Check for updates'), findsOneWidget);
  });

  testWidgets('the missed tasks card can be switched off in the Tasks tab', (tester) async {
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(home: Consumer(builder: (context, r, _) {
        ref = r;
        return const SettingsScreen();
      })),
    ));
    await settle(tester);
    await tester.tap(find.widgetWithText(Tab, 'Tasks'));
    await settle(tester);
    expect(ref.read(missedCardProvider), isTrue);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Missed tasks card'));
    await settle(tester);
    expect(ref.read(missedCardProvider), isFalse);
  });
}
