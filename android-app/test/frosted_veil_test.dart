import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/core/theme/glass.dart';
import 'package:prinotes/features/settings/presentation/background_picker.dart';

void main() {
  Future<List<BoxDecoration>> decorations(WidgetTester tester, ThemeStyle style, {Color? tint}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [glassInitialProvider.overrideWithValue(GlassSettings(style: style, cardOpacity: 0, background: 'dotgrid'))],
      child: MaterialApp(home: Scaffold(body: GlassPanel(blur: false, tint: tint, child: const SizedBox(width: 80, height: 40)))),
    ));
    return tester
        .widgetList<Container>(find.descendant(of: find.byType(GlassPanel), matching: find.byType(Container)))
        .expand((c) => [c.decoration, c.foregroundDecoration])
        .whereType<BoxDecoration>()
        .toList();
  }

  for (final style in [ThemeStyle.frosted, ThemeStyle.liquid]) {
    testWidgets('$style cards have the frosted veil even when fully see-through', (tester) async {
      final d = await decorations(tester, style);
      final veil = d.firstWhere((x) => x.gradient != null && (x.gradient as LinearGradient).colors.length == 3,
          orElse: () => throw TestFailure('no veil: $d'));
      final g = veil.gradient as LinearGradient;
      expect(g.colors, kFrostVeil);
      expect((veil.border as Border).top.color, Colors.white.withOpacity(0.28));
      expect(d.any((x) => x.gradient is LinearGradient && (x.gradient as LinearGradient).colors.first == Colors.white.withOpacity(0.35)),
          isTrue, reason: 'the light line along the top edge');
    });
  }

  testWidgets('a coloured note keeps its colour in the veil', (tester) async {
    final d = await decorations(tester, ThemeStyle.frosted, tint: Colors.green);
    final veil = d.firstWhere((x) => x.gradient != null && (x.gradient as LinearGradient).colors.length == 3);
    expect((veil.gradient as LinearGradient).colors.first.green, greaterThan((veil.gradient as LinearGradient).colors.first.red));
  });

  testWidgets('the background gallery sheet is solid enough to read', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    await tester.pumpWidget(ProviderScope(
      overrides: [glassInitialProvider.overrideWithValue(const GlassSettings(style: ThemeStyle.frosted))],
      child: MaterialApp(home: Scaffold(body: BackgroundRow(onPickPhoto: () async {}))),
    ));
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.backgroundColor!.opacity, greaterThanOrEqualTo(0.95));
  });
}
