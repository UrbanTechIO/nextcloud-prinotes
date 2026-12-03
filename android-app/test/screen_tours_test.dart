import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/data/local/database.dart';
import 'package:prinotes/features/money/money_block.dart';
import 'package:prinotes/features/money/money_card.dart';
import 'package:prinotes/features/notes/providers/notes_provider.dart';
import 'package:prinotes/features/settings/presentation/settings_screen.dart';
import 'package:prinotes/features/todo/data/todo_repository.dart';
import 'package:prinotes/features/todo/presentation/missed_card.dart';
import 'package:prinotes/features/todo/presentation/todo_detail_sheet.dart';
import 'package:prinotes/features/todo/presentation/todo_screen.dart';
import 'package:prinotes/features/todo/providers/todo_provider.dart';
import 'package:prinotes/features/tour/tour.dart';

import 'tour_walk.dart';

String daysAgo(int n) => localDateString(DateTime.now().subtract(Duration(days: n)));

void main() {
  late AppDatabase db;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in [
      'dexterous.com/flutter/local_notifications',
      'plugins.it_nomads.com/flutter_secure_storage',
      'plugins.flutter.io/local_auth',
      'dev.fluttercommunity.plus/package_info',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (call) async => switch (call.method) {
            'readAll' => <String, String>{},
            'getAll' => {'appName': 'PriNotes', 'packageName': 'com.prinotes.app', 'version': '1.2.10', 'buildNumber': '14'},
            _ => null,
          });
    }
  });
  tearDown(() => db.close());

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.4;
    addTearDown(tester.view.reset);
  }

  Future<int> addTasks(WidgetTester tester, {bool missed = true, bool finished = true}) async => (await tester.runAsync(() async {
        final l = await db.insertTodoList(TodoListsCompanion.insert(title: 'Home', createdAt: 1, updatedAt: 1));
        final id = await db.insertTodo(TodosCompanion.insert(listLocalId: l, title: 'Buy milk', createdAt: 1, updatedAt: 1));
        if (missed) {
          await db.insertTodo(TodosCompanion.insert(listLocalId: l, title: 'Pay bill', createdAt: 2, updatedAt: 1, dueDate: Value(daysAgo(2))));
        }
        if (finished) {
          await db.insertTodo(TodosCompanion.insert(listLocalId: l, title: 'Old', createdAt: 3, updatedAt: 1, isDone: const Value(true)));
        }
        return id;
      }))!;

  Widget app(Widget home, {Set<String> seen = const {}}) => ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          todoViewInitialProvider.overrideWithValue(const TodoViewSel.smart('all')),
          todoRepositoryProvider.overrideWith((ref) => TodoRepository(db)),
          tourSeenInitialProvider.overrideWithValue(seen),
        ],
        child: MaterialApp(home: home),
      );

  Future<void> loadDb(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('To-Do page: every control, with the missed card, which then needs no tour of its own', (tester) async {
    phone(tester);
    await addTasks(tester);
    await tester.pumpWidget(app(const TodoScreen()));
    await loadDb(tester);
    expect(await walkTour(tester),
        ['New task', 'Missed tasks', 'Finish a task', 'Important', 'Task details', 'Finished', 'Lists', 'Sync']);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('tour-title')), findsNothing, reason: 'the missed card is covered');
    await finish(tester);
  });

  testWidgets('someone who knows the pages gets the missed card alone', (tester) async {
    phone(tester);
    await addTasks(tester);
    await tester.pumpWidget(app(const Scaffold(body: MissedTasksCard()), seen: {'notes', 'todo'}));
    await loadDb(tester);
    expect(await walkTour(tester), ['Missed tasks']);
    await finish(tester);
  });

  testWidgets('task details: every part', (tester) async {
    phone(tester);
    final id = await addTasks(tester, missed: false, finished: false);
    await tester.pumpWidget(app(Builder(
      builder: (context) => Scaffold(body: TextButton(onPressed: () => showTodoDetailSheet(context, id), child: const Text('open'))),
    )));
    await loadDb(tester);
    await tester.tap(find.text('open'));
    await loadDb(tester);
    expect(await walkTour(tester), ['Steps', 'Due date', 'Reminder', 'Repeat', 'Category', 'Note']);
    await finish(tester);
  });

  testWidgets('Settings: every tab', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(const SettingsScreen()));
    await loadDb(tester);
    expect(await walkTour(tester), ['Account', 'Security', 'Tasks', 'Look', 'About']);
    await tester.tap(find.widgetWithText(Tab, 'About'));
    await tester.pumpAndSettle();
    expect(find.text('Replay app tour'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('Money block: name, speak, typing, balance', (tester) async {
    phone(tester);
    await tester.pumpWidget(app(Scaffold(
      body: SingleChildScrollView(
        child: MoneyCard(
          block: const MoneyBlock(name: 'Cash', currency: 'USD', startCents: 1000, entries: []),
          onChanged: (_) {},
          onDelete: () {},
        ),
      ),
    )));
    expect(await walkTour(tester), ['Money block', 'Speak', 'Take or add', 'Balance']);
    await finish(tester);
  });
}
