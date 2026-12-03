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

void main() {
  Future<void> pumpPanel(WidgetTester tester, ThemeStyle style, {bool group = true}) {
    Widget panel = const GlassPanel(blur: false, child: SizedBox(width: 100, height: 40));
    if (group) panel = BackdropGroup(child: panel);
    return tester.pumpWidget(ProviderScope(
      overrides: [glassInitialProvider.overrideWithValue(GlassSettings(style: style))],
      child: MaterialApp(home: Scaffold(body: panel)),
    ));
  }

  Iterable<BackdropFilter> filters(WidgetTester tester) => tester.widgetList<BackdropFilter>(find.byType(BackdropFilter));

  for (final style in [ThemeStyle.frosted, ThemeStyle.liquid]) {
    testWidgets('$style cards in a list get the shared blur', (tester) async {
      await pumpPanel(tester, style);
      final f = filters(tester).toList();
      expect(f, hasLength(1));
      expect(f.single.backdropGroupKey, isNull, reason: 'grouped() takes the key from the BackdropGroup');
      expect(find.ancestor(of: find.byType(BackdropFilter), matching: find.byType(BackdropGroup)), findsOneWidget);
    });
  }

  testWidgets('Classic cards are not blurred', (tester) async {
    await pumpPanel(tester, ThemeStyle.classic);
    expect(filters(tester), isEmpty);
  });

  testWidgets('outside a list group a card stays unblurred (each blur alone is costly)', (tester) async {
    await pumpPanel(tester, ThemeStyle.frosted, group: false);
    expect(filters(tester), isEmpty);
  });

  testWidgets('the To-Do list shares one blur group for its cards', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (_) async => null);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.runAsync(() async {
      final l = await db.insertTodoList(TodoListsCompanion.insert(title: 'Home', createdAt: 1, updatedAt: 1));
      await db.insertTodo(TodosCompanion.insert(listLocalId: l, title: 'Buy milk', createdAt: 1, updatedAt: 1));
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        glassInitialProvider.overrideWithValue(const GlassSettings(style: ThemeStyle.frosted)),
        todoViewInitialProvider.overrideWithValue(const TodoViewSel.smart('all')),
        todoRepositoryProvider.overrideWith((ref) => TodoRepository(db)),
      ],
      child: const MaterialApp(home: TodoScreen()),
    ));
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    final card = find.ancestor(of: find.text('Buy milk'), matching: find.byType(GlassPanel));
    expect(find.descendant(of: card, matching: find.byType(BackdropFilter)), findsOneWidget);
    expect(find.ancestor(of: card, matching: find.byType(BackdropGroup)), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });
}
