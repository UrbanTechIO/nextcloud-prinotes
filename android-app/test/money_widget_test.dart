import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/core/router/app_router.dart';
import 'package:prinotes/data/local/database.dart';
import 'package:prinotes/features/money/money_action_screen.dart';
import 'package:prinotes/features/money/money_actions.dart';
import 'package:prinotes/features/money/money_block.dart';
import 'package:prinotes/features/notes/providers/notes_provider.dart';

const cash = MoneyBlock(name: 'Cash box', currency: 'USD', startCents: 100000, entries: []);

String content({Map<String, MoneyBlock> blocks = const {'m1': cash}, List<String>? inText}) => jsonEncode({
      'version': 'quill-1.0',
      'delta': [
        {'insert': 'hi\n'},
        for (final id in inText ?? blocks.keys) ...[
          {
            'insert': {'money': id}
          },
          {'insert': '\n'},
        ],
      ],
      'images': <String, dynamic>{},
      'strokes': <dynamic>[],
      'money': {for (final e in blocks.entries) e.key: e.value.toMap()},
    });

const line = MoneyEntry(id: 'e1', date: '2026-11-28', description: 'Fuel', cents: 3000, isOut: true);

Future<int> addNote(AppDatabase db, String body, {String title = 'Money note', bool locked = false, bool trashed = false}) =>
    db.into(db.notes).insert(NotesCompanion.insert(
          title: Value(title),
          content: Value(body),
          createdAt: 1,
          updatedAt: 1,
          isLocked: Value(locked),
          isTrashed: Value(trashed),
          hasLocalChanges: const Value(false),
          isSynced: const Value(true),
        ));

void main() {
  group('widget links', () {
    test('a link says what to do and on which block', () {
      final a = MoneyAction.fromUri(Uri.parse('money://speak?note=12&block=m1'))!;
      expect((a.kind, a.noteId, a.blockId), ('speak', 12, 'm1'));
      expect(a.route, '/money/speak/12/m1');
      expect(MoneyAction.fromUri(Uri.parse('money://open?note=3&block=ab'))!.route, '/note/3');
    });

    test('other or broken links are ignored', () {
      for (final bad in ['todo://open?id=1', 'money://steal?note=1&block=a', 'money://add?block=a', 'money://add?note=x&block=a', 'money://add?note=1', 'money://add?note=1&block=a%2Fb']) {
        expect(MoneyAction.fromUri(Uri.parse(bad)), isNull, reason: bad);
      }
      expect(MoneyAction.fromUri(null), isNull);
    });
  });

  group('adding a line to a note', () {
    test('the line goes into the right block and everything else stays', () {
      final out = addEntryToContent(content(blocks: {'m1': cash, 'm2': cash}), 'm2', line)!;
      final c = jsonDecode(out) as Map;
      expect(MoneyBlock.fromMap((c['money'] as Map)['m2'] as Map).balanceCents, 97000);
      expect(MoneyBlock.fromMap((c['money'] as Map)['m1'] as Map).balanceCents, 100000);
      expect(c['delta'], (jsonDecode(content(blocks: {'m1': cash, 'm2': cash})) as Map)['delta']);
    });

    test('a block that is gone from the note gets nothing', () {
      expect(addEntryToContent(content(), 'zzz', line), isNull);
      expect(addEntryToContent(content(inText: []), 'm1', line), isNull);
      expect(addEntryToContent('not json', 'm1', line), isNull);
    });
  });

  group('what the widget can show', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('every block in an open note, with its balance', () async {
      final id = await addNote(db, content());
      final list = moneyBlocksIn(await db.select(db.notes).get());
      expect(list.single.toJson(), {'noteId': id, 'blockId': 'm1', 'note': 'Money note', 'name': 'Cash box', 'balance': '1,000 USD', 'negative': false});
    });

    test('locked, hidden and trashed notes and removed blocks are left out', () async {
      await addNote(db, content(), locked: true);
      await addNote(db, content(), trashed: true);
      final hidden = await addNote(db, content());
      await db.setNoteHidden(hidden, hidden: true);
      await addNote(db, content(inText: []));
      expect(moneyBlocksIn(await db.select(db.notes).get()), isEmpty);
    });
  });

  group('the screen opened from the widget', () {
    late AppDatabase db;
    var closed = 0;
    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      closed = 0;
    });
    tearDown(() => db.close());

    Future<void> open(WidgetTester tester, int noteId, {String kind = 'add', MoneyEntry? spoken}) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: MoneyActionScreen(
            kind: kind,
            noteId: noteId,
            blockId: 'm1',
            speak: (c, b) async => spoken,
            onClose: (c) => closed++,
            sync: (_) {},
          ),
        ),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
    }

    Future<Note> note(WidgetTester tester, int id) async => (await tester.runAsync(() => db.getNoteById(id)))!;

    testWidgets('Add saves the typed line in the note, marks it for sync and closes', (tester) async {
      final id = (await tester.runAsync(() => addNote(db, content())))!;
      await open(tester, id);
      expect(find.text('Take money'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('money-amount')), '30');
      await tester.tap(find.text('Save'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
      final n = await note(tester, id);
      final block = MoneyBlock.fromMap(((jsonDecode(n.content) as Map)['money'] as Map)['m1'] as Map);
      expect(block.balanceCents, 97000);
      expect(n.hasLocalChanges, isTrue);
      expect(n.isSynced, isFalse);
      expect(closed, 1);
    });

    testWidgets('Speak saves the confirmed line', (tester) async {
      final id = (await tester.runAsync(() => addNote(db, content())))!;
      await open(tester, id, kind: 'speak', spoken: line);
      final n = await note(tester, id);
      expect(n.content, contains('Fuel'));
      expect(closed, 1);
    });

    testWidgets('cancelling changes nothing and closes', (tester) async {
      final id = (await tester.runAsync(() => addNote(db, content())))!;
      await open(tester, id);
      await tester.tap(find.text('Cancel'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect((await note(tester, id)).content, content());
      expect(closed, 1);
    });

    testWidgets('a locked note is never changed from the widget', (tester) async {
      final id = (await tester.runAsync(() => addNote(db, content(), locked: true)))!;
      await open(tester, id, kind: 'speak', spoken: line);
      expect(find.textContaining('not available'), findsOneWidget);
      expect((await note(tester, id)).content, content());
      await tester.tap(find.text('Close'));
      expect(closed, 1);
    });
  });

  test('the router keeps a widget page asked for while locked', () {
    expect(
      appRedirect(isSetup: true, isLocked: true, isAuthenticated: false, loc: '/money/speak/1/m1', pending: '/money/speak/1/m1'),
      '/lock',
    );
    expect(pendingForLock(target: '/lock', loc: '/money/speak/1/m1'), '/money/speak/1/m1');
    expect(
      appRedirect(isSetup: true, isLocked: false, isAuthenticated: true, loc: '/', pending: '/money/speak/1/m1'),
      '/money/speak/1/m1',
    );
  });
}
