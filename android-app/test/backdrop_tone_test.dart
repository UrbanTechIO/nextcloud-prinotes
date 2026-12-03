import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/core/theme/glass.dart';

void main() {
  GlassBackgroundPreset preset(String id) => kGlassBackgrounds.firstWhere((p) => p.id == id);

  test('every background gives a dark card colour in its own hue', () {
    for (final p in kGlassBackgrounds) {
      final t = HSLColor.fromColor(presetTone(p));
      expect(t.lightness, inInclusiveRange(0.1, 0.25), reason: p.id);
    }
    final sunset = HSLColor.fromColor(presetTone(preset('sunset'))).hue;
    final ocean = HSLColor.fromColor(presetTone(preset('ocean'))).hue;
    final forest = HSLColor.fromColor(presetTone(preset('forest'))).hue;
    expect(sunset < 40 || sunset > 300, isTrue, reason: 'sunset is red/orange: $sunset');
    expect(ocean, inInclusiveRange(180, 240));
    expect(forest, inInclusiveRange(100, 180));
  });

  testWidgets('a photo gives a dark card colour in its main hue', (tester) async {
    final path = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 40), Paint()..color = const Color(0xFF2E7D32)); // green photo
      final img = await rec.endRecording().toImage(40, 40);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      final f = File('${Directory.systemTemp.path}/tone_test.png');
      await f.writeAsBytes(png!.buffer.asUint8List());
      return f.path;
    }))!;
    final tone = (await tester.runAsync(() => imageTone(path)))!;
    final h = HSLColor.fromColor(tone);
    expect(h.hue, inInclusiveRange(100, 150));
    expect(h.lightness, inInclusiveRange(0.1, 0.25));
    expect(await tester.runAsync(() => imageTone('/no/such/file.png')), isNull);
  });

  Future<List<Color>> fills(WidgetTester tester, String bg, {Color? tint}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [glassInitialProvider.overrideWithValue(GlassSettings(style: ThemeStyle.frosted, cardOpacity: 1, background: bg))],
      child: MaterialApp(home: Scaffold(body: GlassPanel(blur: false, tint: tint, child: const SizedBox(width: 50, height: 20)))),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    return tester
        .widgetList<Container>(find.descendant(of: find.byType(GlassPanel), matching: find.byType(Container)))
        .map((c) => (c.decoration as BoxDecoration?)?.color)
        .whereType<Color>()
        .toList();
  }

  testWidgets('cards take the background colour', (tester) async {
    expect(await fills(tester, 'sunset'), contains(presetTone(preset('sunset'))));
    expect(await fills(tester, 'ocean'), contains(presetTone(preset('ocean'))));
  });

  testWidgets('a note with its own colour keeps it', (tester) async {
    final sunset = await fills(tester, 'sunset', tint: Colors.green);
    final ocean = await fills(tester, 'ocean', tint: Colors.green);
    expect(sunset, ocean, reason: 'the background does not change a coloured note');
    expect(sunset, isNot(contains(presetTone(preset('sunset')))));
  });
}
