import 'dart:convert';

import 'spoken_numbers.dart';

/// What the user asked a Money block to do. The AI only reads the sentence; all sums are done by the app.
class MoneyCommand {
  /// Money taken out (true) or put in (false).
  final bool isOut;

  /// The amount in cents, so that sums are exact.
  final int cents;
  final String description;
  const MoneyCommand({required this.isOut, required this.cents, required this.description});
}

const _largest = 1e12;

/// The instructions sent to the on-device model with the user's sentence.
String moneyPrompt(String sentence) => '''
You read one sentence about money in a cash ledger. Answer with JSON only, no other text.
Format: {"type":"out" or "in","amount":number,"description":"short text"}
"out" means money was taken or spent. "in" means money was added or returned.
If the sentence is not about adding or taking money, answer {"type":"none"}.
Copy the amount exactly as said. Never calculate.

Sentence: took 30 for fuel
{"type":"out","amount":30,"description":"Fuel"}
Sentence: add two hundred from the client
{"type":"in","amount":200,"description":"From the client"}
Sentence: how are you
{"type":"none"}
Sentence: $sentence
''';

/// Reads the model's answer. Null when it is not a clear, sensible money command.
MoneyCommand? parseMoneyAnswer(String answer) {
  final start = answer.indexOf('{');
  final end = answer.indexOf('}', start + 1);
  if (start < 0 || end < 0) return null;
  Object? json;
  try {
    json = jsonDecode(answer.substring(start, answer.lastIndexOf('}') + 1));
  } catch (_) {
    return null;
  }
  if (json is! Map) return null;
  final type = json['type'];
  if (type != 'out' && type != 'in') return null;
  final raw = json['amount'];
  final double? amount = raw is num
      ? raw.toDouble()
      : raw is String
          ? double.tryParse(raw.replaceAll(RegExp(r'[^0-9.\-]'), ''))
          : null;
  if (amount == null || !amount.isFinite || amount <= 0 || amount > _largest) return null;
  final cents = (amount * 100).round();
  if (cents <= 0) return null;
  var description = '${json['description'] ?? ''}'.trim();
  if (description.length > 120) description = description.substring(0, 120);
  return MoneyCommand(isOut: type == 'out', cents: cents, description: description);
}

/// A safety check: when the sentence has the amount in digits, the model's amount must be one of them.
/// Amounts said in words cannot be checked here; the confirm card is the check for those.
bool amountMatchesSpeech(int cents, String sentence) {
  final numbers = [
    for (final m in RegExp(r'\d[\d,]*(\.\d+)?').allMatches(sentence))
      double.tryParse(m.group(0)!.replaceAll(',', '')),
  ].whereType<double>().toList();
  if (numbers.isEmpty) return true;
  return numbers.any((n) => (n * 100).round() == cents);
}

/// The AI's command checked against the sentence itself. Null when digits in the sentence disagree with the
/// AI. An amount said in words that the app can work out for certain replaces the AI's reading of it.
MoneyCommand? checkAmount(MoneyCommand command, String sentence) {
  if (RegExp(r'\d').hasMatch(sentence)) {
    return amountMatchesSpeech(command.cents, sentence) ? command : null;
  }
  if (sentence.toLowerCase().contains('cent')) return command; // "five dollars and fifty cents"
  final said = spokenNumbers(sentence);
  if (said.length != 1 || said.single <= 0 || said.single * 100 == command.cents) return command;
  return MoneyCommand(isOut: command.isOut, cents: said.single * 100, description: command.description);
}
