import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/money_block.dart';

MoneyEntry out(String id, int cents, [String desc = 'x']) =>
    MoneyEntry(id: id, date: '2026-11-28', description: desc, cents: cents, isOut: true);
MoneyEntry into(String id, int cents) =>
    MoneyEntry(id: id, date: '2026-11-28', description: 'in', cents: cents, isOut: false);

void main() {
  group('amounts', () {
    test('typed amounts become cents', () {
      expect(parseAmount('245'), 24500);
      expect(parseAmount('12.5'), 1250);
      expect(parseAmount('12.05'), 1205);
      expect(parseAmount('1,250.50'), 125050);
      expect(parseAmount(' 80 '), 8000);
      expect(parseAmount('0'), 0);
    });

    test('what is not an amount is refused', () {
      for (final bad in ['', 'abc', '-5', '1.234', '1.2.3', '1e30', '99999999999999', '.', '12a']) {
        expect(parseAmount(bad), isNull, reason: bad);
      }
    });

    test('cents are shown with thousands separators, without .00', () {
      expect(formatCents(24500), '245');
      expect(formatCents(1250), '12.50');
      expect(formatCents(125050), '1,250.50');
      expect(formatCents(100000000), '1,000,000');
      expect(formatCents(-8000), '-80');
      expect(formatCents(-5), '-0.05');
      expect(formatCents(0), '0');
    });
  });

  group('a money block', () {
    final block = MoneyBlock(name: 'Cash box', currency: 'USD', startCents: 100000, entries: []);

    test('the balance is the start, minus money out, plus money in', () {
      final b = block.add(out('a', 24500)).add(into('b', 5000)).add(out('c', 1250));
      expect(b.balanceCents, 100000 - 24500 + 5000 - 1250);
    });

    test('sums stay exact with many small amounts', () {
      var b = MoneyBlock(name: 'n', currency: 'USD', startCents: 100, entries: []);
      for (var i = 0; i < 10; i++) {
        b = b.add(out('e$i', 10));
      }
      expect(b.balanceCents, 0);
    });

    test('the balance can go below zero', () {
      expect(block.add(out('a', 150000)).balanceCents, -50000);
    });

    test('editing and deleting a line recalculates', () {
      final b = block.add(out('a', 100)).add(out('b', 200));
      expect(b.update(out('a', 500, 'changed')).balanceCents, 100000 - 700);
      expect(b.update(out('a', 500, 'changed')).entries.first.description, 'changed');
      expect(b.remove('a').balanceCents, 100000 - 200);
      expect(b.remove('missing').entries.length, 2);
    });

    test('changes make a new block and leave the old one alone', () {
      block.add(out('a', 1));
      expect(block.entries, isEmpty);
    });

    test('it is saved in the note and read back the same', () {
      final b = block.add(out('a', 24500, 'General expenses'));
      final again = MoneyBlock.fromMap(b.toMap());
      expect(again.toMap(), b.toMap());
      expect(b.toMap()['start'], 100000);
      expect((b.toMap()['entries'] as List).single, {
        'id': 'a',
        'date': '2026-11-28',
        'desc': 'General expenses',
        'cents': 24500,
        'out': true,
      });
    });

    test('damaged data is read as far as it makes sense', () {
      final b = MoneyBlock.fromMap({
        'name': 5,
        'start': 'x',
        'entries': [
          {'id': 'ok', 'cents': 100, 'out': true},
          {'cents': 100},
          {'id': 'neg', 'cents': -3},
          'junk',
        ],
      });
      expect(b.name, 'Money');
      expect(b.currency, '');
      expect(b.startCents, 0);
      expect(b.entries.map((e) => e.id), ['ok']);
    });

    test('new line ids differ', () {
      expect(newEntryId(), isNot(newEntryId()));
    });

    test('today is written as year-month-day', () {
      expect(dateText(DateTime(2026, 3, 7)), '2026-03-07');
    });
  });
}
