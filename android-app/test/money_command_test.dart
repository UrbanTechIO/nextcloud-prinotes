import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/money_command.dart';

void main() {
  group('reading the AI answer', () {
    test('plain JSON becomes a command, with money kept in cents', () {
      final c = parseMoneyAnswer('{"type":"out","amount":245,"description":"General expenses"}')!;
      expect(c.isOut, isTrue);
      expect(c.cents, 24500);
      expect(c.description, 'General expenses');
    });

    test('code fences and chatter around the JSON are ignored', () {
      final c = parseMoneyAnswer('Sure!\n```json\n{"type": "in", "amount": 12.5, "description": "change"}\n```')!;
      expect(c.isOut, isFalse);
      expect(c.cents, 1250);
    });

    test('an amount written as text with a currency sign or commas is understood', () {
      expect(parseMoneyAnswer('{"type":"out","amount":"1,250","description":"rent"}')!.cents, 125000);
      expect(parseMoneyAnswer('{"type":"out","amount":"\$80.05","description":"x"}')!.cents, 8005);
    });

    test('anything that is not a clear money command gives nothing', () {
      expect(parseMoneyAnswer('{"type":"none"}'), isNull);
      expect(parseMoneyAnswer('{"type":"out","amount":0,"description":"x"}'), isNull);
      expect(parseMoneyAnswer('{"type":"out","amount":-5,"description":"x"}'), isNull);
      expect(parseMoneyAnswer('{"type":"out","description":"x"}'), isNull);
      expect(parseMoneyAnswer('{"type":"steal","amount":5}'), isNull);
      expect(parseMoneyAnswer('I do not know'), isNull);
      expect(parseMoneyAnswer('{broken'), isNull);
      expect(parseMoneyAnswer(''), isNull);
    });

    test('an absurdly large or non-finite amount is refused', () {
      expect(parseMoneyAnswer('{"type":"out","amount":1e30,"description":"x"}'), isNull);
    });

    test('a missing description is empty and a long one is cut', () {
      expect(parseMoneyAnswer('{"type":"out","amount":5}')!.description, '');
      expect(parseMoneyAnswer('{"type":"out","amount":5,"description":"${'a' * 300}"}')!.description.length, 120);
    });
  });

  group('checking the spoken amount', () {
    test('digits the user said must match the amount the AI chose', () {
      expect(amountMatchesSpeech(24500, 'I took 245 dollars'), isTrue);
      expect(amountMatchesSpeech(24500, 'I took 254 dollars'), isFalse);
      expect(amountMatchesSpeech(125000, 'rent was 1,250'), isTrue);
      expect(amountMatchesSpeech(1250, '12.50 coffee'), isTrue);
    });

    test('amounts said in words cannot be checked and are let through to the confirm card', () {
      expect(amountMatchesSpeech(8000, 'spent eighty on groceries'), isTrue);
    });

    test('the prompt carries the sentence and asks for JSON only', () {
      final p = moneyPrompt('spent 5 on tea');
      expect(p, contains('spent 5 on tea'));
      expect(p, contains('JSON'));
    });
  });
}
