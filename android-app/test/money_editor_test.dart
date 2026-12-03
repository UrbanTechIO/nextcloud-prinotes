import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/money_block.dart';
import 'package:prinotes/features/money/money_card.dart';
import 'package:prinotes/features/notes/presentation/widgets/note_page_editor.dart';

Map<String, dynamic> boxMap() => const MoneyBlock(name: 'Cash box', currency: 'USD', startCents: 100000, entries: []).toMap();

Map<String, dynamic> noteWithMoney() => {
      'version': 'quill-1.0',
      'delta': [
        {'insert': 'before\n'},
        {
          'insert': {'money': 'm1'}
        },
        {'insert': '\nafter\n'},
      ],
      'images': <String, dynamic>{},
      'strokes': <dynamic>[],
      'money': {'m1': boxMap()},
    };

Map<String, dynamic> plainNote() => {
      'version': 'quill-1.0',
      'delta': [
        {'insert': 'hello\n'}
      ],
      'images': <String, dynamic>{},
      'strokes': <dynamic>[],
    };

List<String> moneyIdsInDelta(Map<String, dynamic> content) => [
      for (final op in (content['delta'] as List))
        if ((op as Map)['insert'] is Map && (op['insert'] as Map).containsKey('money')) (op['insert'] as Map)['money'] as String,
    ];

void main() {
  final changes = <Map<String, dynamic>>[];
  setUp(changes.clear);

  Future<GlobalKey<NotePageEditorState>> open(WidgetTester tester, Map<String, dynamic> content) async {
    final key = GlobalKey<NotePageEditorState>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 360, height: 700, child: NotePageEditor(key: key, content: content, onChanged: changes.add)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    return key;
  }

  testWidgets('a note with a money block shows the card, and saving keeps it', (tester) async {
    final key = await open(tester, noteWithMoney());
    expect(find.byType(MoneyCard), findsOneWidget);
    expect(find.text('1,000 USD'), findsOneWidget);
    final c = key.currentState!.currentContent();
    expect(moneyIdsInDelta(c), ['m1']);
    expect((c['money'] as Map)['m1'], boxMap());
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a new block is added at the cursor and saved', (tester) async {
    final key = await open(tester, plainNote());
    key.currentState!.addMoneyBlock('m2', boxMap());
    await tester.pump(const Duration(milliseconds: 200));
    final c = key.currentState!.currentContent();
    expect(moneyIdsInDelta(c), ['m2']);
    expect((c['money'] as Map)['m2']['name'], 'Cash box');
    expect(changes, isNotEmpty);
    expect(find.byType(MoneyCard), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('taking money from the card is saved in the note', (tester) async {
    final key = await open(tester, noteWithMoney());
    await tester.tap(find.byKey(const ValueKey('money-take')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('money-amount')), '245');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final box = MoneyBlock.fromMap((key.currentState!.currentContent()['money'] as Map)['m1'] as Map);
    expect(box.balanceCents, 75500);
    expect(find.text('755 USD'), findsOneWidget);
    expect(changes, isNotEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('removing the block takes it out of the text and the saved note', (tester) async {
    final key = await open(tester, noteWithMoney());
    await tester.tap(find.byKey(const ValueKey('money-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    final c = key.currentState!.currentContent();
    expect(moneyIdsInDelta(c), isEmpty);
    expect(c.containsKey('money'), isFalse);
    expect(find.byType(MoneyCard), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a note without money has no money field', (tester) async {
    final key = await open(tester, plainNote());
    expect(key.currentState!.currentContent().containsKey('money'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
