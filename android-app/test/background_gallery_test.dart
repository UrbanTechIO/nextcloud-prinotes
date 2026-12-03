import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/core/theme/glass.dart';
import 'package:prinotes/features/settings/presentation/background_picker.dart';

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
  });

  test('the new backgrounds are there, in their groups', () {
    List<String> ids(String g) => [for (final p in kGlassBackgrounds) if (p.group == g) p.id];
    expect(ids('Colour'), ['aurora', 'sunset', 'forest', 'ocean', 'rose', 'ember', 'graphite', 'midnight', 'lavender', 'coffee']);
    expect(ids('Pattern'), ['dotgrid', 'glowdots']);
    expect(ids('Lights'), ['bokeh', 'bluebokeh', 'rain', 'city']);
    expect(GlassSettings.fromStored(background: 'city').background, 'city', reason: 'a stored new id is kept');
  });

  testWidgets('every background draws', (tester) async {
    for (final p in kGlassBackgrounds) {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(width: 400, height: 800, child: GlassBackdrop(background: p.id))));
      expect(tester.takeException(), isNull, reason: p.id);
    }
  });

  late ProviderContainer c;
  Future<void> pumpRow(WidgetTester tester, String bg) async {
    tester.view.physicalSize = const Size(1080, 2340); // a phone, upright
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    c = ProviderContainer(overrides: [
      glassInitialProvider.overrideWithValue(GlassSettings(style: ThemeStyle.frosted, background: bg)),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(home: Scaffold(body: BackgroundRow(onPickPhoto: () async {}))),
    ));
    await tester.pumpAndSettle();
  }

  Finder tile(String id) => find.byKey(ValueKey('bg-$id'));

  testWidgets('Settings shows one short row: the current background, three more and See all', (tester) async {
    await pumpRow(tester, 'lavender');
    expect(find.byKey(const ValueKey('bg-row')), findsOneWidget);
    final shown = tester.widgetList(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('bg-') && w.key != const ValueKey('bg-row')));
    expect(shown.length, 4);
    expect(tile('lavender'), findsOneWidget);
    expect(find.text('See all'), findsOneWidget);
  });

  testWidgets('See all opens the gallery on the current group; a tap applies the background', (tester) async {
    await pumpRow(tester, 'bokeh');
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    for (final g in ['Colour', 'Pattern', 'Lights', 'Your photo']) {
      expect(find.widgetWithText(ChoiceChip, g), findsOneWidget, reason: g);
    }
    expect(find.text('City lights'), findsOneWidget, reason: 'opens on Lights, where Bokeh is');
    expect(find.text('Midnight'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Colour'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Midnight'), find.byType(GridView), const Offset(0, -150));
    expect(find.text('Midnight'), findsOneWidget);
    await tester.tap(find.text('Midnight'));
    await tester.pumpAndSettle();
    expect(c.read(glassProvider).background, 'midnight');
    expect(find.text('Midnight'), findsOneWidget, reason: 'the gallery stays open to try more');

    await tester.tap(find.widgetWithText(ChoiceChip, 'Your photo'));
    await tester.pumpAndSettle();
    expect(find.text('Add photo'), findsOneWidget);
  });
}
