import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Waits for a page's tour, clicks through it with Next / Done and returns the step titles.
Future<List<String>> walkTour(WidgetTester tester) async {
  final titles = <String>[];
  // the page builds, then its tour waits for it to settle
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(milliseconds: 400));
  for (var guard = 0; guard < 20; guard++) {
    final title = find.byKey(const ValueKey('tour-title'));
    if (title.evaluate().isEmpty) break;
    titles.add(tester.widget<Text>(title).data!);
    final next = find.text('Next');
    await tester.tap(next.evaluate().isNotEmpty ? next : find.text('Done'));
    await tester.pump(const Duration(milliseconds: 400));
  }
  return titles;
}
