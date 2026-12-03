import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/data/local/database.dart';
import 'package:prinotes/features/notes/providers/notes_provider.dart';
import 'package:prinotes/features/todo/data/todo_repository.dart';
import 'package:prinotes/features/todo/presentation/missed_card.dart';
import 'package:prinotes/features/todo/presentation/todo_screen.dart';
import 'package:prinotes/features/todo/providers/todo_provider.dart';

String daysAgo(int n) => localDateString(DateTime.now().subtract(Duration(days: n)));

final dots = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('missed-dot'));

void main() {
  late AppDatabase db;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (_) async => null);
  });
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 400)); // the glow repeats, so no pumpAndSettle
    }
  }

  Future<Map<String, int>> addTasks(WidgetTester tester) async => (await tester.runAsync(() async {
        final l = await db.insertTodoList(TodoListsCompanion.insert(title: 'Home', createdAt: 1, updatedAt: 1));
        Future<int> add(String title, String? due, {bool done = false}) => db.insertTodo(TodosCompanion.insert(
            listLocalId: l, title: title, createdAt: 1, updatedAt: 1, dueDate: Value(due), isDone: Value(done)));
        return {
          'bill': await add('Pay bill', daysAgo(3)),
          'dentist': await add('Call dentist', daysAgo(1)),
          'old done': await add('Done long ago', daysAgo(5), done: true),
          'today': await add('Water plants', daysAgo(0)),
          'none': await add('Someday', null),
        };
      }))!;

  Widget app(Widget home) => ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todoViewInitialProvider.overrideWithValue(const TodoViewSel.smart('all')),
          todoRepositoryProvider.overrideWith((ref) => TodoRepository(db)),
        ],
        child: MaterialApp(home: home),
      );

  test('missed tasks: open, due before today, in the order they were made', () {
    Todo t(int id, String? due, {bool done = false}) => Todo(
        id: id, listLocalId: 1, title: '$id', isDone: done, dueDate: due, isImportant: false, isDeleted: false,
        reminderSent: false, steps: '[]', sortOrder: 0, createdAt: 1, updatedAt: 1, version: 0, isSynced: false,
        hasLocalChanges: false);
    final today = daysAgo(0);
    final ids = missedTodos([t(1, daysAgo(1)), t(2, daysAgo(4)), t(3, today), t(4, null), t(5, daysAgo(2), done: true)], today)
        .map((x) => x.id);
    expect(ids, [1, 2]);
  });

  testWidgets('one card at a time, a dot for each, a swipe shows the next', (tester) async {
    await addTasks(tester);
    await tester.pumpWidget(app(const Scaffold(body: MissedTasksCard())));
    await settle(tester);
    expect(find.text('Pay bill'), findsOneWidget);
    expect(find.text('Call dentist'), findsNothing, reason: 'only one card shows');
    expect(dots, findsNWidgets(2));
    expect(find.text('3 days late · Home'), findsOneWidget);

    await tester.drag(find.byKey(const ValueKey('missed-card')), const Offset(-200, 0));
    await settle(tester);
    expect(find.text('Call dentist'), findsOneWidget);
    expect(find.text('Pay bill'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the circle finishes the task and the card goes away', (tester) async {
    final ids = await addTasks(tester);
    await tester.pumpWidget(app(const Scaffold(body: MissedTasksCard())));
    await settle(tester);
    await tester.tap(find.byKey(ValueKey('missed-check-${ids['bill']}')));
    await settle(tester);
    expect((await tester.runAsync(() => db.getTodoById(ids['bill']!)))!.isDone, isTrue);
    expect(find.text('Pay bill'), findsNothing);
    expect(find.text('Call dentist'), findsOneWidget);
    expect(dots, findsNothing, reason: 'no dots for a single card');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a tap on the card opens the task', (tester) async {
    await addTasks(tester);
    await tester.pumpWidget(app(const Scaffold(body: MissedTasksCard())));
    await settle(tester);
    await tester.tap(find.text('Pay bill'));
    await settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('switched off in Settings: not shown', (tester) async {
    await addTasks(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        missedCardInitialProvider.overrideWithValue(false),
      ],
      child: const MaterialApp(home: Scaffold(body: MissedTasksCard())),
    ));
    await settle(tester);
    expect(find.text('Pay bill'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('nothing missed: nothing shown', (tester) async {
    await tester.pumpWidget(app(const Scaffold(body: MissedTasksCard())));
    await settle(tester);
    expect(find.byKey(const ValueKey('missed-card')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the To-Do page shows the card, and missed tasks stay in the list too', (tester) async {
    final ids = await addTasks(tester);
    await tester.pumpWidget(app(const TodoScreen()));
    await settle(tester);
    expect(find.byType(MissedTasksCard), findsOneWidget);
    expect(find.byKey(ValueKey('card-${ids['bill']}')), findsOneWidget);
    expect(find.byKey(ValueKey('card-${ids['dentist']}')), findsOneWidget);
    expect(find.byKey(ValueKey('card-${ids['today']}')), findsOneWidget);
    expect(find.byKey(ValueKey('card-${ids['none']}')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
