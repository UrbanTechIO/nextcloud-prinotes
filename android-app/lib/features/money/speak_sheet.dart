import 'dart:async';

import 'package:flutter/material.dart';

import 'ai_engine.dart';
import 'download_progress.dart';
import 'model_setup.dart';
import 'money_block.dart';
import 'money_command.dart';
import 'money_dialogs.dart';
import 'speech_input.dart';

/// The AI as the voice window needs it: getting the model ready and reading a sentence.
abstract class MoneyBrain implements ModelSource {
  Future<String> generate(String prompt);
}

/// Listens to a spoken money command, shows what it understood, and returns the line once the user confirms.
/// Null when cancelled. Nothing is ever saved without Confirm (or Save after Edit).
Future<MoneyEntry?> showSpeakSheet(BuildContext context, MoneyBlock block, {SpeechInput? speech, MoneyBrain? brain}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<MoneyEntry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => SpeakSheet(block: block, speech: speech ?? PhoneSpeech(), brain: brain ?? AiEngine()),
  );
}

enum _Step { preparing, listening, thinking, confirm, problem }

class SpeakSheet extends StatefulWidget {
  final MoneyBlock block;
  final SpeechInput speech;
  final MoneyBrain brain;
  const SpeakSheet({super.key, required this.block, required this.speech, required this.brain});

  @override
  State<SpeakSheet> createState() => _SpeakSheetState();
}

class _SpeakSheetState extends State<SpeakSheet> {
  _Step _step = _Step.preparing;
  String _heard = '';
  String _problem = '';
  bool _canRetry = false;
  DownloadProgress? _progress;
  bool _downloading = false;
  MoneyEntry? _draft;
  StreamSubscription<SpeechEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void dispose() {
    _sub?.cancel();
    widget.speech.cancel();
    super.dispose();
  }

  void _fail(String message, {bool retry = true}) {
    if (!mounted) return;
    setState(() {
      _step = _Step.problem;
      _problem = message;
      _canRetry = retry;
    });
  }

  Future<void> _begin() async {
    try {
      if (await widget.brain.status() != 'available') {
        if (mounted) setState(() => _downloading = true);
        await prepareModel(widget.brain, onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        });
      }
    } on ModelUnavailable {
      return _fail('This phone does not offer the on-device AI. Use Take and Add instead.', retry: false);
    } catch (e) {
      return _fail('The AI model could not be prepared. Check the connection and try again.\n$e');
    }
    if (!mounted) return;
    _listen();
  }

  Future<void> _listen() async {
    if (!await widget.speech.hasPermission()) {
      return _fail('Allow the microphone for PriNotes in the phone settings, then try again.');
    }
    if (!mounted) return;
    setState(() {
      _step = _Step.listening;
      _heard = '';
      _draft = null;
    });
    unawaited(_sub?.cancel());
    _sub = widget.speech.listen().listen((e) {
      if (!mounted) return;
      if (e.partialText != null) {
        setState(() => _heard = e.partialText!);
      } else if (e.finalText != null) {
        _understand(e.finalText!);
      } else if (e.failure != null) {
        _fail(e.failure == 'no-speech'
            ? 'I did not hear anything. Try again.'
            : e.failure == 'no-permission'
                ? 'Allow the microphone for PriNotes in the phone settings, then try again.'
                : 'Speech recognition is not working right now (${e.failure}).');
      }
    });
  }

  Future<void> _understand(String sentence) async {
    if (sentence.trim().isEmpty) return _fail('I did not hear anything. Try again.');
    setState(() {
      _heard = sentence;
      _step = _Step.thinking;
    });
    MoneyCommand? command;
    try {
      command = parseMoneyAnswer(await widget.brain.generate(moneyPrompt(sentence)));
    } catch (e) {
      return _fail('The AI could not read that. Try again.\n$e');
    }
    if (command != null) command = checkAmount(command, sentence);
    if (!mounted) return;
    if (command == null) {
      return _fail('I did not understand that as money taken or added. Say, for example, "245 for general expenses".');
    }
    setState(() {
      _step = _Step.confirm;
      _draft = MoneyEntry(
        id: newEntryId(),
        date: dateText(DateTime.now()),
        description: command!.description,
        cents: command.cents,
        isOut: command.isOut,
      );
    });
  }

  Future<void> _edit() async {
    final r = await showMoneyEntry(context, existing: _draft, isOut: _draft!.isOut);
    if (r == null || !mounted) return; // back to the confirm card
    Navigator.pop(context, r.delete ? null : r.entry);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final faint = scheme.onSurface.withOpacity(0.7);
    final currency = widget.block.currency.isEmpty ? '' : ' ${widget.block.currency}';

    final List<Widget> body;
    switch (_step) {
      case _Step.preparing:
        body = [
          if (_downloading) ...[
            const Text('Getting the AI ready. This is a one-time download; Wi-Fi is best.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: _progress?.fraction, minHeight: 8),
            const SizedBox(height: 6),
            if (_progress != null) Text(_progress!.text, textAlign: TextAlign.center),
          ] else
            const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
        ];
      case _Step.listening:
        body = [
          Icon(Icons.mic_rounded, size: 46, color: scheme.primary),
          const SizedBox(height: 6),
          const Text('Listening…', textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text(_heard.isEmpty ? 'For example: "245 for general expenses"' : _heard,
              textAlign: TextAlign.center, style: TextStyle(fontSize: _heard.isEmpty ? 13 : 18, color: _heard.isEmpty ? faint : null)),
        ];
      case _Step.thinking:
        body = [
          Text(_heard, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 14),
          const LinearProgressIndicator(minHeight: 4),
        ];
      case _Step.confirm:
        final d = _draft!;
        final after = widget.block.add(d).balanceCents;
        body = [
          Text('“$_heard”', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: faint)),
          const SizedBox(height: 12),
          Text('${d.isOut ? 'Take' : 'Add'} ${formatCents(d.cents)}$currency',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: d.isOut ? Colors.redAccent : Colors.greenAccent.shade400)),
          const SizedBox(height: 4),
          Text(d.description.isEmpty ? 'No description' : d.description, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Text('Balance ${formatCents(widget.block.balanceCents)} → ${formatCents(after)}$currency',
              textAlign: TextAlign.center, style: TextStyle(color: faint)),
        ];
      case _Step.problem:
        body = [
          if (_heard.isNotEmpty) ...[
            Text(_heard, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: faint)),
            const SizedBox(height: 10),
          ],
          Text(_problem, textAlign: TextAlign.center),
        ];
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.block.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: faint)),
          const SizedBox(height: 12),
          ...body,
          const SizedBox(height: 18),
          Row(children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            const Spacer(),
            if (_step == _Step.listening) FilledButton(onPressed: widget.speech.stop, child: const Text('Done')),
            if (_step == _Step.problem && _canRetry)
              FilledButton(
                onPressed: () {
                  setState(() {
                    _step = _Step.preparing;
                    _downloading = false;
                  });
                  _begin();
                },
                child: const Text('Try again'),
              ),
            if (_step == _Step.confirm) ...[
              OutlinedButton(onPressed: _edit, child: const Text('Edit')),
              const SizedBox(width: 8),
              FilledButton(onPressed: () => Navigator.pop(context, _draft), child: const Text('Confirm')),
            ],
          ]),
        ]),
      ),
    );
  }
}
