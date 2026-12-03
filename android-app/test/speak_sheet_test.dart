import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/download_progress.dart';
import 'package:prinotes/features/money/money_block.dart';
import 'package:prinotes/features/money/money_card.dart';
import 'package:prinotes/features/money/speak_sheet.dart';
import 'package:prinotes/features/money/speech_input.dart';

class FakeSpeech implements SpeechInput {
  bool allowed = true;
  int starts = 0;
  int stops = 0;
  int cancels = 0;
  StreamController<SpeechEvent>? events;

  @override
  Future<bool> hasPermission() async => allowed;
  @override
  Stream<SpeechEvent> listen() {
    starts++;
    events = StreamController<SpeechEvent>();
    return events!.stream;
  }

  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> cancel() async => cancels++;
}

class FakeBrain implements MoneyBrain {
  String state = 'available';
  String answer = '{"type":"out","amount":245,"description":"General expenses"}';
  Object? failWith;
  final prompts = <String>[];
  late Completer<void> downloaded;
  void Function(DownloadProgress)? report;

  @override
  Future<String> status() async => state;
  @override
  Future<void> download({void Function(DownloadProgress progress)? onProgress}) {
    report = onProgress;
    downloaded = Completer<void>();
    return downloaded.future;
  }

  @override
  Future<String> generate(String prompt) async {
    prompts.add(prompt);
    if (failWith != null) throw failWith!;
    return answer;
  }
}

void main() {
  late FakeSpeech speech;
  late FakeBrain brain;
  MoneyEntry? result;
  var closed = false;
  const block = MoneyBlock(name: 'Cash box', currency: 'USD', startCents: 100000, entries: []);

  setUp(() {
    speech = FakeSpeech();
    brain = FakeBrain();
    result = null;
    closed = false;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showSpeakSheet(context, block, speech: speech, brain: brain);
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> say(WidgetTester tester, String text) async {
    speech.events!.add(SpeechEvent.done(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpAndSettle();
  }

  testWidgets('it listens at once and shows the words as they are heard', (tester) async {
    await open(tester);
    expect(speech.starts, 1);
    expect(find.text('Listening…'), findsOneWidget);
    speech.events!.add(const SpeechEvent.partial('245 for gen'));
    await tester.pump();
    expect(find.text('245 for gen'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
    expect(result, isNull);
    expect(speech.cancels, greaterThan(0));
  });

  testWidgets('a sentence becomes a confirm card, and Confirm gives the line', (tester) async {
    await open(tester);
    await say(tester, '245 for general expenses');
    expect(brain.prompts.single, contains('245 for general expenses'));
    expect(find.text('Take 245 USD'), findsOneWidget);
    expect(find.text('General expenses'), findsOneWidget);
    expect(find.text('Balance 1,000 → 755 USD'), findsOneWidget);
    expect(result, isNull, reason: 'nothing is saved before Confirm');
    await tester.tap(find.text('Confirm'));
    await finish(tester);
    expect(result!.cents, 24500);
    expect(result!.isOut, isTrue);
    expect(result!.description, 'General expenses');
    expect(result!.date, dateText(DateTime.now()));
  });

  testWidgets('money coming in is shown as Add', (tester) async {
    brain.answer = '{"type":"in","amount":500,"description":"Salary bonus"}';
    await open(tester);
    await say(tester, 'add 500 salary bonus');
    expect(find.text('Add 500 USD'), findsOneWidget);
    expect(find.text('Balance 1,000 → 1,500 USD'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
    expect(result, isNull);
  });

  testWidgets('an amount said in words is worked out by the app', (tester) async {
    brain.answer = '{"type":"out","amount":300.5,"description":"Electrician"}';
    await open(tester);
    await say(tester, 'paid the electrician three hundred and five');
    expect(find.text('Take 305 USD'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('Edit lets you correct the line before it is saved', (tester) async {
    await open(tester);
    await say(tester, '245 for general expenses');
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('money-amount')), '240');
    await tester.tap(find.text('Save'));
    await finish(tester);
    expect(result!.cents, 24000);
    expect(result!.description, 'General expenses');
  });

  testWidgets('what is not a money sentence says so and can be tried again', (tester) async {
    brain.answer = '{"type":"none"}';
    await open(tester);
    await say(tester, 'what is the weather');
    expect(find.textContaining('did not understand'), findsOneWidget);
    expect(find.text('what is the weather'), findsOneWidget, reason: 'shows what was heard');
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(speech.starts, 2);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('an AI amount that does not match the digits heard is refused', (tester) async {
    brain.answer = '{"type":"out","amount":254,"description":"x"}';
    await open(tester);
    await say(tester, 'I took 245 dollars');
    expect(find.textContaining('did not understand'), findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('hearing nothing says so', (tester) async {
    await open(tester);
    speech.events!.add(const SpeechEvent.failed('no-speech'));
    await tester.pump();
    expect(find.textContaining('did not hear'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('without the microphone permission nothing listens', (tester) async {
    speech.allowed = false;
    await open(tester);
    expect(find.textContaining('Allow the microphone'), findsOneWidget);
    expect(speech.starts, 0);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('the one-time model download shows its progress, then listens', (tester) async {
    brain.state = 'downloadable';
    await open(tester);
    expect(find.textContaining('one-time download'), findsOneWidget);
    expect(speech.starts, 0);
    brain.report!(const DownloadProgress(done: 1 << 20, total: 4 << 20));
    await tester.pump();
    expect(find.text('1.0 MB of 4.0 MB (25%)'), findsOneWidget);
    brain.state = 'available';
    brain.downloaded.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(speech.starts, 1);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('a phone without the AI says so', (tester) async {
    brain.state = 'unavailable';
    await open(tester);
    expect(find.textContaining('does not offer'), findsOneWidget);
    expect(speech.starts, 0);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('an AI error is shown, not a crash', (tester) async {
    brain.failWith = Exception('busy');
    await open(tester);
    await say(tester, '245 for rent');
    expect(find.textContaining('could not read'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('tapping Done while listening asks the recogniser to finish', (tester) async {
    await open(tester);
    await tester.tap(find.text('Done'));
    expect(speech.stops, 1);
    await tester.tap(find.text('Cancel'));
    await finish(tester);
  });

  testWidgets('the card has a Speak button that adds the confirmed line', (tester) async {
    var current = block;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, set) => MoneyCard(
            block: current,
            onChanged: (b) => set(() => current = b),
            onDelete: () {},
            speak: (context, b) async =>
                const MoneyEntry(id: 'v', date: '2026-11-28', description: 'Voice', cents: 100, isOut: true),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('money-speak')));
    await tester.pump();
    expect(current.entries.single.description, 'Voice');
  });
}
