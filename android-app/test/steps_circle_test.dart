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
import 'package:prinotes/features/todo/presentation/todo_detail_sheet.dart';
import 'package:prinotes/features/todo/todo_navigation.dart';
import 'package:prinotes/features/todo/widget/todo_widget_bridge.dart';

String daysAgo(int n) => localDateString(DateTime.now().subtract(Duration(days: n)));

void main() {
  late AppDatabase db;
  late TodoRepository repo;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TodoRepository(db);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (_) async => null);
  });
  tearDown(() => db.close());

  Future<int> task(String title, {List<bool>? steps, bool done = false, String? due}) async {
    final l = (await db.getAllTodoLists()).firstOrNull?.id ??
        await db.insertTodoList(TodoListsCompanion.insert(title: 'Home', createdAt: 1, updatedAt: 1));
    return db.insertTodo(TodosCompanion.insert(
      listLocalId: l,
      title: title,
      createdAt: 1,
      updatedAt: 1,
      isDone: Value(done),
      dueDate: Value(due),
      steps: Value(TodoStep.encode([for (var i = 0; i < (steps?.length ?? 0); i++) TodoStep('s$i', 'Step $i', steps![i])])),
    ));
  }

  Future<List<bool>> stepsOf(int id) async => TodoStep.decode((await db.getTodoById(id))!.steps).map((s) => s.done).toList();

  group('the round check on a task', () {
    test('without steps it finishes the task, as before', () async {
      final id = await task('Plain');
      expect(await repo.tapCircle(id), CircleResult.finished);
      expect((await db.getTodoById(id))!.isDone, isTrue);
    });

    test('with two or more unfinished steps it only opens the steps', () async {
      final id = await task('Trip', steps: [false, false, true]);
      expect(await repo.tapCircle(id), CircleResult.stepsOpened);
      final t = (await db.getTodoById(id))!;
      expect(t.isDone, isFalse);
      expect(await stepsOf(id), [false, false, true]);
    });

    test('with one unfinished step left it finishes the task and that step', () async {
      final id = await task('Trip', steps: [true, false, true]);
      expect(await repo.tapCircle(id), CircleResult.finished);
      expect((await db.getTodoById(id))!.isDone, isTrue);
      expect(await stepsOf(id), [true, true, true]);
    });

    test('with all steps done but the task open it finishes the task', () async {
      final id = await task('Trip', steps: [true, true]);
      expect(await repo.tapCircle(id), CircleResult.finished);
      expect((await db.getTodoById(id))!.isDone, isTrue);
    });

    test('on a finished task it puts the task back among the unfinished, steps unchanged', () async {
      final id = await task('Trip', steps: [true, true], done: true);
      expect(await repo.tapCircle(id), CircleResult.reopened);
      expect((await db.getTodoById(id))!.isDone, isFalse);
      expect(await stepsOf(id), [true, true]);
    });
  });

  group('ticking a step', () {
    test('a step among several leaves the task open', () async {
      final id = await task('Trip', steps: [false, false, false]);
      await repo.toggleStep(id, 's0');
      expect((await db.getTodoById(id))!.isDone, isFalse);
      expect(await stepsOf(id), [true, false, false]);
    });

    test('the last step finishes the whole task', () async {
      final id = await task('Trip', steps: [true, true, false]);
      await repo.toggleStep(id, 's2');
      final t = (await db.getTodoById(id))!;
      expect(t.isDone, isTrue);
      expect(t.doneAt, isNotNull);
    });

    test('unticking a step of a finished task puts the task back', () async {
      final id = await task('Trip', steps: [true, true], done: true);
      await repo.toggleStep(id, 's1');
      expect((await db.getTodoById(id))!.isDone, isFalse);
      expect(await stepsOf(id), [true, false]);
    });

    test('an unknown step changes nothing', () async {
      final id = await task('Trip', steps: [false, false]);
      await repo.toggleStep(id, 'nope');
      expect(await stepsOf(id), [false, false]);
    });
  });

  group('the home-screen widget', () {
    test('counts the unfinished steps it hands to the widget', () {
      expect(unfinishedSteps(TodoStep.encode(const [TodoStep('a', 'a', true), TodoStep('b', 'b', false), TodoStep('c', 'c', false)])), 2);
      expect(unfinishedSteps('[]'), 0);
      expect(unfinishedSteps('rubbish'), 0);
    });

    test('the widget link says when the steps should open', () {
      expect(stepsFromWidgetUri(Uri.parse('todo://open?id=5&steps=1')), isTrue);
      expect(stepsFromWidgetUri(Uri.parse('todo://open?id=5')), isFalse);
      expect(stepsFromWidgetUri(null), isFalse);
      expect(taskIdFromWidgetUri(Uri.parse('todo://open?id=5&steps=1')), 5);
    });

    test('a tap that slipped through on a task with several open steps does not finish it', () async {
      final many = await task('Trip', steps: [false, false]);
      final one = await task('Last', steps: [false]);
      await completeFromWidget(repo, many);
      await completeFromWidget(repo, one);
      expect((await db.getTodoById(many))!.isDone, isFalse);
      expect((await db.getTodoById(one))!.isDone, isTrue);
    });
  });

  group('on screen', () {
    void phone(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.4;
      addTearDown(tester.view.reset);
    }

    Widget app(Widget home) => ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            todoViewInitialProvider.overrideWithValue(const TodoViewSel.smart('all')),
            todoRepositoryProvider.overrideWith((ref) => TodoRepository(db)),
          ],
          child: MaterialApp(home: home),
        );

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('the steps open inside the task card, can be ticked, and the last one finishes the task', (tester) async {
      phone(tester);
      final id = (await tester.runAsync(() => task('Trip', steps: [false, false, false])))!;
      await tester.pumpWidget(app(const TodoScreen()));
      await settle(tester);
      expect(find.text('Step 0'), findsNothing, reason: 'closed until the circle is tapped');

      await tester.tap(find.byKey(ValueKey('check-$id')));
      await settle(tester);
      expect(find.text('Step 0'), findsOneWidget);
      expect(find.text('Step 2'), findsOneWidget);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isFalse);

      await tester.tap(find.text('Step 0'));
      await settle(tester);
      expect(await tester.runAsync(() => stepsOf(id)), [true, false, false]);

      await tester.tap(find.byKey(ValueKey('check-$id'))); // two left: still only steps
      await settle(tester);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isFalse);
      expect(find.text('Step 1'), findsNothing, reason: 'a second tap closes the steps');
      await tester.tap(find.byKey(ValueKey('check-$id')));
      await settle(tester);
      expect(find.text('Step 1'), findsOneWidget);

      await tester.tap(find.text('Step 1'));
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('check-$id'))); // one left: acts as a normal task
      await settle(tester);
      final t = (await tester.runAsync(() => db.getTodoById(id)))!;
      expect(t.isDone, isTrue);
      expect(await tester.runAsync(() => stepsOf(id)), [true, true, true]);
      await finish(tester);
    });

    testWidgets('ticking the last step in the list finishes the task', (tester) async {
      phone(tester);
      final id = (await tester.runAsync(() => task('Trip', steps: [true, false])))!;
      // two steps, one open: the circle would finish it, so open the list by hand through a second open step
      await tester.runAsync(() => repo.toggleStep(id, 's0')); // now both open
      await tester.pumpWidget(app(const TodoScreen()));
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('check-$id')));
      await settle(tester);
      await tester.tap(find.text('Step 0'));
      await settle(tester);
      await tester.tap(find.text('Step 1'));
      await settle(tester);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isTrue);
      await finish(tester);
    });

    testWidgets('the widget opens the app with that task\'s steps already open', (tester) async {
      phone(tester);
      final id = (await tester.runAsync(() => task('Trip', steps: [false, false, false])))!;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todoViewInitialProvider.overrideWithValue(const TodoViewSel.smart('all')),
          todoRepositoryProvider.overrideWith((ref) => TodoRepository(db)),
          todoStepsToOpenProvider.overrideWith((ref) => id),
        ],
        child: const MaterialApp(home: TodoScreen()),
      ));
      await settle(tester);
      expect(find.text('Step 0'), findsOneWidget);
      expect(find.text('Step 2'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('the task details: the check explains, the steps finish the task', (tester) async {
      phone(tester);
      final id = (await tester.runAsync(() => task('Trip', steps: [false, false])))!;
      await tester.pumpWidget(app(Builder(
        builder: (context) => Scaffold(body: TextButton(onPressed: () => showTodoDetailSheet(context, id), child: const Text('open'))),
      )));
      await settle(tester);
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.byType(Checkbox).first); // the task's own check
      await settle(tester);
      expect(find.textContaining('Tick off the steps first'), findsOneWidget);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isFalse);
      await tester.tap(find.byType(Checkbox).at(1));
      await settle(tester);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isFalse);
      await tester.tap(find.byType(Checkbox).at(2));
      await settle(tester);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isTrue);
      await finish(tester);
    });

    testWidgets('the missed tasks card opens the steps inside the card too', (tester) async {
      phone(tester);
      final id = (await tester.runAsync(() => task('Late trip', steps: [false, false], due: daysAgo(2))))!;
      await tester.pumpWidget(app(const Scaffold(body: SingleChildScrollView(child: MissedTasksCard()))));
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('missed-check-$id')));
      await settle(tester);
      expect(find.text('Step 0'), findsOneWidget);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isFalse);
      await tester.tap(find.text('Step 0'));
      await settle(tester);
      await tester.tap(find.byKey(ValueKey('missed-check-$id'))); // one left
      await settle(tester);
      expect((await tester.runAsync(() => db.getTodoById(id)))!.isDone, isTrue);
      await finish(tester);
    });
  });
}
