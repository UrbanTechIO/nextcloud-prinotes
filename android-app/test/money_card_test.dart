import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/money_block.dart';
import 'package:prinotes/features/money/money_card.dart';

void main() {
  late MoneyBlock current;
  var deleted = false;

  MoneyEntry line(String id, int cents, String desc, {bool isOut = true}) =>
      MoneyEntry(id: id, date: '2026-11-28', description: desc, cents: cents, isOut: isOut);

  MoneyBlock box([List<MoneyEntry> entries = const []]) =>
      MoneyBlock(name: 'Cash box', currency: 'USD', startCents: 100000, entries: entries);

  Future<void> show(WidgetTester tester, MoneyBlock block) async {
    current = block;
    deleted = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (_, set) => MoneyCard(
              block: current,
              onChanged: (b) => set(() => current = b),
              onDelete: () => deleted = true,
            ),
          ),
        ),
      ),
    ));
  }

  Future<void> type(WidgetTester tester, String key, String text) async =>
      tester.enterText(find.byKey(ValueKey(key)), text);

  testWidgets('shows the name, the lines and the balance', (tester) async {
    await show(tester, box([line('a', 24500, 'General expenses')]));
    expect(find.text('Cash box'), findsOneWidget);
    expect(find.text('General expenses'), findsOneWidget);
    expect(find.text('−245'), findsOneWidget);
    expect(find.text('755 USD'), findsOneWidget);
  });

  testWidgets('Take adds a line of money out and updates the balance', (tester) async {
    await show(tester, box());
    await tester.tap(find.byKey(const ValueKey('money-take')));
    await tester.pumpAndSettle();
    await type(tester, 'money-amount', '245');
    await type(tester, 'money-desc', 'General expenses');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(current.entries.single.isOut, isTrue);
    expect(current.entries.single.cents, 24500);
    expect(find.text('755 USD'), findsOneWidget);
  });

  testWidgets('Add puts money in', (tester) async {
    await show(tester, box());
    await tester.tap(find.byKey(const ValueKey('money-add')));
    await tester.pumpAndSettle();
    await type(tester, 'money-amount', '50.5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(current.entries.single.isOut, isFalse);
    expect(find.text('+50.50'), findsOneWidget);
    expect(find.text('1,050.50 USD'), findsOneWidget);
  });

  testWidgets('a wrong or empty amount is not saved and says why', (tester) async {
    await show(tester, box());
    await tester.tap(find.byKey(const ValueKey('money-take')));
    await tester.pumpAndSettle();
    for (final bad in ['', '0', 'abc', '-3']) {
      await type(tester, 'money-amount', bad);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount above 0'), findsOneWidget, reason: bad);
    }
    expect(current.entries, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('tapping a line edits it', (tester) async {
    await show(tester, box([line('a', 24500, 'General expenses')]));
    await tester.tap(find.text('General expenses'));
    await tester.pumpAndSettle();
    await type(tester, 'money-amount', '100');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(current.entries.single.cents, 10000);
    expect(current.entries.single.id, 'a');
    expect(current.entries.single.date, '2026-11-28');
    expect(find.text('900 USD'), findsOneWidget);
  });

  testWidgets('a line can be deleted from its window', (tester) async {
    await show(tester, box([line('a', 24500, 'General expenses')]));
    await tester.tap(find.text('General expenses'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(current.entries, isEmpty);
    expect(find.text('1,000 USD'), findsOneWidget);
  });

  testWidgets('the name, currency and starting amount can be changed', (tester) async {
    await show(tester, box());
    await tester.tap(find.text('Cash box'));
    await tester.pumpAndSettle();
    await type(tester, 'money-name', 'Wallet');
    await type(tester, 'money-currency', 'EUR');
    await type(tester, 'money-start', '300');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(current.name, 'Wallet');
    expect(find.text('300 EUR'), findsOneWidget);
  });

  testWidgets('only the latest five lines show until you ask for all', (tester) async {
    await show(tester, box([for (var i = 1; i <= 8; i++) line('e$i', 100, 'line $i')]));
    expect(find.text('line 1'), findsNothing);
    expect(find.text('line 8'), findsOneWidget);
    await tester.tap(find.text('Show all 8 lines'));
    await tester.pump();
    expect(find.text('line 1'), findsOneWidget);
  });

  testWidgets('removing the whole block asks first', (tester) async {
    await show(tester, box([line('a', 1, 'x')]));
    await tester.tap(find.byKey(const ValueKey('money-delete')));
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(deleted, isTrue);
  });

  testWidgets('a card fits a narrow screen with long text and large numbers', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, MoneyBlock(name: 'A very long name for a cash box ' * 2, currency: 'USD', startCents: maxCents, entries: [line('a', maxCents, 'a long description ' * 6)]));
    expect(tester.takeException(), isNull);
  });
}
