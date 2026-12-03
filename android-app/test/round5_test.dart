import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/core/theme/glass.dart';
import 'package:prinotes/data/local/database.dart';
import 'package:prinotes/features/notes/providers/notes_provider.dart';
import 'package:prinotes/features/todo/data/todo_repository.dart';
import 'package:prinotes/features/todo/presentation/todo_screen.dart';
import 'package:prinotes/features/todo/providers/todo_provider.dart';

Todo _todo(int id, int list, {bool done = false, int? doneAt}) => Todo(
      id: id,
      listLocalId: list,
      title: 't$id',
      isDone: done,
      doneAt: doneAt,
      isImportant: false,
      isDeleted: false,
      reminderSent: false,
      steps: '[]',
      sortOrder: 0,
      createdAt: 1,
      updatedAt: 1,
      version: 0,
      isSynced: false,
      hasLocalChanges: false,
    );

void main() {
  group('All tasks lists every finished task', () {
    test('old ones and ones from every category too', () {
      final todos = [
        _todo(1, 10, done: true, doneAt: 1), // finished long ago
        _todo(2, 20, done: true, doneAt: null), // finished on the server, no time known
        _todo(3, 30, done: true, doneAt: DateTime.now().millisecondsSinceEpoch ~/ 1000),
        _todo(4, 30),
      ];
      final ids = finishedTodosFor(todos, const [], const TodoViewSel.smart('all'), '2026-12-03').map((t) => t.id);
      expect(ids.toSet(), {1, 2, 3});
    });
  });

  group('card transparency', () {
    Future<List<Color>> colors(WidgetTester tester, ThemeStyle style, double cardOpacity, {Color? tint}) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [glassInitialProvider.overrideWithValue(GlassSettings(style: style, cardOpacity: cardOpacity))],
        child: MaterialApp(home: Scaffold(body: GlassPanel(blur: false, tint: tint, child: const SizedBox(width: 100, height: 40)))),
      ));
      return tester
          .widgetList<Container>(find.descendant(of: find.byType(GlassPanel), matching: find.byType(Container)))
          .map((c) => (c.decoration as BoxDecoration?)?.color)
          .whereType<Color>()
          .toList();
    }

    for (final style in [ThemeStyle.frosted, ThemeStyle.liquid]) {
      for (final tint in [null, Colors.red]) {
        testWidgets('0% transparency is a solid card ($style, tint $tint)', (tester) async {
          final c = await colors(tester, style, 1.0, tint: tint);
          expect(c.any((x) => x.alpha == 255), isTrue, reason: '$c');
        });
      }
      testWidgets('100% transparency shows the background through ($style)', (tester) async {
        final c = await colors(tester, style, 0.0);
        expect(c.every((x) => x.alpha < 60), isTrue, reason: '$c');
      });
    }

    testWidgets('the slider reads as transparency: 0% when the cards are solid', (tester) async {
      final s = const GlassSettings(cardOpacity: 1, headerOpacity: 0.25);
      expect(transparencyPercent(s.cardOpacity), 0);
      expect(transparencyPercent(s.headerOpacity), 75);
      expect(opacityFromTransparency(0.3), closeTo(0.7, 1e-9));
    });
  });

  group('the round check on a task', () {
    late AppDatabase db;
    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'), (_) async => null);
    });
    tearDown(() => db.close());

    Future<int> setUpTask(WidgetTester tester) async {
      final id = (await tester.runAsync(() async {
        final l = await db.insertTodoList(TodoListsCompanion.insert(title: 'Home', createdAt: 1, updatedAt: 1));
        return db.insertTodo(TodosCompanion.insert(listLocalId: l, title: 'Buy milk', createdAt: 1, updatedAt: 1));
      }))!;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todoViewInitialProvider.overrideWithValue(const TodoViewSel.smart('all')),
          todoRepositoryProvider.overrideWith((ref) => TodoRepository(db)),
        ],
        child: const MaterialApp(home: TodoScreen()),
      ));
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      return id;
    }

    // Spots around the circle that used to open the task instead: left edge, above and below the circle.
    for (final (dx, dy, name) in [(-14.0, 0.0, 'left of it'), (0.0, -16.0, 'above it'), (0.0, 16.0, 'below it'), (12.0, 10.0, 'beside it')]) {
      testWidgets('a tap $name finishes the task instead of opening it', (tester) async {
        final id = await setUpTask(tester);
        final card = tester.getRect(find.byKey(ValueKey('card-$id')));
        final circle = tester.getCenter(find.byKey(ValueKey('check-$id')));
        final at = Offset(circle.dx + dx, (circle.dy + dy).clamp(card.top + 6, card.bottom - 6));
        await tester.tapAt(at);
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump();
        }
        final t = (await tester.runAsync(() => db.getTodoById(id)))!;
        expect(t.isDone, isTrue);
        expect(find.byType(BottomSheet), findsNothing, reason: 'the edit page did not open');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  });
}
