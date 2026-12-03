import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:prinotes/data/local/database.dart';
import 'package:prinotes/features/money/money_action_screen.dart';
import 'package:prinotes/features/money/money_actions.dart';
import 'package:prinotes/features/money/money_block.dart';
import 'package:prinotes/features/notes/presentation/note_editor_screen.dart';
import 'package:prinotes/features/notes/providers/notes_provider.dart';

const cash = MoneyBlock(name: 'Cash box', currency: 'USD', startCents: 100000, entries: []);
const line = MoneyEntry(id: 'e1', date: '2026-11-28', description: 'Fuel', cents: 3000, isOut: true);

String content([MoneyBlock block = cash]) => jsonEncode({
      'version': 'quill-1.0',
      'delta': [
        {'insert': 'hi\n'},
        {
          'insert': {'money': 'm1'}
        },
        {'insert': '\n'},
      ],
      'images': <String, dynamic>{},
      'strokes': <dynamic>[],
      'money': {'m1': block.toMap()},
    });

void leave(WidgetTester t) {
  for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
}

void comeBack(WidgetTester t) {
  for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> addNote() => db.into(db.notes).insert(NotesCompanion.insert(
        title: const Value('Money note'),
        content: Value(content()),
        createdAt: 1,
        updatedAt: 1,
      ));

  group('what the home-screen window is asked to do', () {
    test('comes from the widget as three words', () {
      final a = MoneyAction.fromArgs(['speak', '12', 'm1'])!;
      expect((a.kind, a.noteId, a.blockId), ('speak', 12, 'm1'));
    });

    test('anything else is ignored', () {
      for (final bad in <List<String>>[[], ['speak'], ['open', '1', 'm1'], ['add', 'x', 'm1'], ['add', '1', 'a/b'], ['zzz', '1', 'm1']]) {
        expect(MoneyAction.fromArgs(bad), isNull, reason: '$bad');
      }
    });
  });

  testWidgets('over the home screen the page is see-through and shows no title', (tester) async {
    final id = (await tester.runAsync(addNote))!;
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        home: MoneyActionScreen(
          kind: 'add',
          noteId: id,
          blockId: 'm1',
          overlay: true,
          onClose: (_) {},
          sync: (_) {},
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, Colors.transparent);
    expect(find.text('Cash box'), findsNothing);
    expect(find.text('Take money'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an open editor picks up a line added from the home screen, and does not overwrite it', (tester) async {
    final id = (await tester.runAsync(addNote))!;
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => NoteEditorScreen(noteId: id)),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp.router(routerConfig: router),
    ));
    Future<void> settle() async {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
    }

    await settle();
    expect(find.text('1,000 USD'), findsOneWidget);

    leave(tester);
    await settle();
    // the home-screen window writes to the same note
    await tester.runAsync(() async {
      await (db.update(db.notes)..where((n) => n.id.equals(id)))
          .write(NotesCompanion(content: Value(addEntryToContent(content(), 'm1', line)!), updatedAt: const Value(2)));
    });
    comeBack(tester);
    await settle();
    expect(find.text('970 USD'), findsOneWidget);

    leave(tester);
    await settle();
    final saved = (await tester.runAsync(() => db.getNoteById(id)))!;
    expect(saved.content, contains('Fuel'));
    comeBack(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 61));
  });
}
