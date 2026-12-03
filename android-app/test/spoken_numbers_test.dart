import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/money_command.dart';
import 'package:prinotes/features/money/spoken_numbers.dart';

MoneyCommand ai(int cents) => MoneyCommand(isOut: true, cents: cents, description: 'x');

void main() {
  group('amounts said in words', () {
    test('are worked out by the app', () {
      expect(spokenNumbers('paid the electrician three hundred and five'), [305]);
      expect(spokenNumbers('spent eighty on groceries'), [80]);
      expect(spokenNumbers('one thousand two hundred and fifty for rent'), [1250]);
      expect(spokenNumbers('twenty-five for tea'), [25]);
      expect(spokenNumbers('a hundred and twenty for gas'), [120]);
      expect(spokenNumbers('two thousand and six'), [2006]);
      expect(spokenNumbers('nineteen'), [19]);
      expect(spokenNumbers('two million three hundred thousand'), [2300000]);
    });

    test('several amounts are all listed', () {
      expect(spokenNumbers('five for bread and seven for milk'), [5, 7]);
    });

    test('unclear phrases such as "twelve fifty" are not guessed', () {
      expect(spokenNumbers('twelve fifty for lunch'), isEmpty);
      expect(spokenNumbers('three five'), isEmpty);
    });

    test('a sentence without number words has none', () {
      expect(spokenNumbers('what is the weather'), isEmpty);
    });
  });

  group('checking the AI amount against the sentence', () {
    test('a wrong reading of a spoken amount is corrected', () {
      final c = checkAmount(ai(30050), 'paid the electrician three hundred and five')!;
      expect(c.cents, 30500);
      expect(c.description, 'x');
      expect(c.isOut, isTrue);
    });

    test('a right reading is left as it is', () {
      expect(checkAmount(ai(8000), 'spent eighty on groceries')!.cents, 8000);
    });

    test('digits that disagree refuse the command', () {
      expect(checkAmount(ai(25400), 'I took 245 dollars'), isNull);
      expect(checkAmount(ai(24500), 'I took 245 dollars')!.cents, 24500);
    });

    test('when it cannot be checked the AI amount goes to the confirm card', () {
      expect(checkAmount(ai(1250), 'twelve fifty for lunch')!.cents, 1250);
      expect(checkAmount(ai(500), 'five for bread and seven for milk')!.cents, 500);
    });

    test('cents said after the number are not overwritten', () {
      expect(checkAmount(ai(550), 'five dollars and fifty cents')!.cents, 550);
    });
  });
}
