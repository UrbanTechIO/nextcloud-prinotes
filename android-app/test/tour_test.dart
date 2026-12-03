import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/tour/tour.dart';

void main() {
  final saved = <String, String>{};
  setUp(() {
    saved.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (call) async {
      final args = (call.arguments as Map?) ?? {};
      switch (call.method) {
        case 'write':
          saved[args['key'] as String] = args['value'] as String;
        case 'read':
          return saved[args['key']];
        case 'delete':
          saved.remove(args['key']);
        case 'readAll':
          return saved;
        case 'deleteAll':
          saved.clear();
      }
      return null;
    });
  });

  final a = GlobalKey(), b = GlobalKey(), missing = GlobalKey();

  Widget page({Set<String> seen = const {}, List<TourStep>? steps}) => ProviderScope(
        overrides: [tourSeenInitialProvider.overrideWithValue(seen)],
        child: MaterialApp(
          home: Scaffold(
            body: TourOnFirstVisit(
              id: 'demo',
              steps: () =>
                  steps ??
                  [
                    TourStep(a, 'New note', 'Tap + to write a note.'),
                    TourStep(missing, 'Not here', 'This one is not on the screen.'),
                    TourStep(b, 'Side menu', 'Notebooks and Settings live here.'),
                  ],
              child: Column(children: [
                KeyedSubtree(key: a, child: const SizedBox(width: 60, height: 40, child: Text('A'))),
                const SizedBox(height: 200),
                KeyedSubtree(key: b, child: const SizedBox(width: 60, height: 40, child: Text('B'))),
              ]),
            ),
          ),
        ),
      );

  testWidgets('first visit: the tour shows step by step, skips what is not on screen, and is remembered', (tester) async {
    await tester.pumpWidget(page());
    await tester.pump(const Duration(seconds: 1)); // the page settles first
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('tour-dot-')), findsNWidgets(2), reason: 'the step whose button is missing is left out');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Side menu'), findsOneWidget);
    expect(find.text('Not here'), findsNothing);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Side menu'), findsNothing);
    expect(saved['tour_seen_demo'], 'true');
  });

  testWidgets('Skip tour ends it and it does not come back', (tester) async {
    await tester.pumpWidget(page());
    await tester.pump(const Duration(seconds: 1)); // the page settles first
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip tour'));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsNothing);
    expect(saved['tour_seen_demo'], 'true');
  });

  testWidgets('an already seen tour does not show', (tester) async {
    await tester.pumpWidget(page(seen: {'demo'}));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsNothing);
  });

  testWidgets('nothing on screen to point at: no tour, and it is kept for later', (tester) async {
    await tester.pumpWidget(page(steps: [TourStep(missing, 'Not here', 'x')]));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Not here'), findsNothing);
    expect(saved.containsKey('tour_seen_demo'), isFalse);
  });

  testWidgets('a control scrolled off the screen is left out', (tester) async {
    final off = GlobalKey();
    await tester.pumpWidget(ProviderScope(
      overrides: [tourSeenInitialProvider.overrideWithValue(<String>{})],
      child: MaterialApp(
        home: Scaffold(
          body: TourOnFirstVisit(
            id: 'demo',
            steps: () => [TourStep(a, 'On screen', 'x'), TourStep(off, 'Off screen', 'y')],
            child: Stack(children: [
              KeyedSubtree(key: a, child: const SizedBox(width: 60, height: 40, child: Text('A'))),
              Positioned(left: 5000, top: 10, child: KeyedSubtree(key: off, child: const SizedBox(width: 60, height: 40))),
            ]),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('On screen'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget, reason: 'only one step');
  });

  test('existing users who update only get the tours for new things', () async {
    expect(await prepareTours(loggedInBefore: true), {'notes', 'todo', 'editor'});
    expect(saved['tours_ready'], 'true');
    expect(await prepareTours(loggedInBefore: true), {'notes', 'todo', 'editor'}, reason: 'read back, not set again');
    saved.clear();
    expect(await prepareTours(loggedInBefore: false), isEmpty, reason: 'a new install sees every tour');
  });

  test('Replay app tour forgets every seen tour', () async {
    final c = ProviderContainer(overrides: [tourSeenInitialProvider.overrideWithValue({'notes', 'money'})]);
    saved['tour_seen_notes'] = 'true';
    saved['tour_seen_money'] = 'true';
    await c.read(tourSeenProvider.notifier).replayAll();
    expect(c.read(tourSeenProvider), isEmpty);
  });

  testWidgets('without the seen list (tests, the widget window) there are no tours at all', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ProviderScope(
        child: TourOnFirstVisit(id: 'x', steps: () => [TourStep(a, 'Hello', 'x')], child: KeyedSubtree(key: a, child: const Text('A'))),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Hello'), findsNothing);
    expect(saved.keys.where((k) => k.startsWith('tour_seen_')), isEmpty);
  });
}
