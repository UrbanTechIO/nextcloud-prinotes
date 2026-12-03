import 'dart:async';

import 'package:flutter/services.dart';
import 'package:record/record.dart';

/// Something the phone's speech recogniser reported.
class SpeechEvent {
  /// Words heard so far (they may still change).
  final String? partialText;

  /// The final sentence.
  final String? finalText;

  /// Why it stopped without a sentence: 'no-speech', 'no-permission', 'unavailable' or 'error-<code>'.
  final String? failure;

  const SpeechEvent.partial(String text)
      : partialText = text,
        finalText = null,
        failure = null;
  const SpeechEvent.done(String text)
      : finalText = text,
        partialText = null,
        failure = null;
  const SpeechEvent.failed(String why)
      : failure = why,
        partialText = null,
        finalText = null;
}

/// Speech to text. Tests give the app a fake one.
abstract class SpeechInput {
  /// Asks for the microphone permission when needed.
  Future<bool> hasPermission();

  /// Starts listening; the stream ends after the final sentence or a failure.
  Stream<SpeechEvent> listen();

  /// The user finished talking: give the sentence.
  Future<void> stop();

  /// Throw it away.
  Future<void> cancel();
}

/// The phone's own recogniser (see SpeechChannel.kt), on the phone itself when it can.
class PhoneSpeech implements SpeechInput {
  static const _channel = MethodChannel('prinotes/speech');
  StreamController<SpeechEvent>? _events;

  @override
  Future<bool> hasPermission() async {
    final recorder = AudioRecorder();
    try {
      return await recorder.hasPermission();
    } finally {
      await recorder.dispose();
    }
  }

  @override
  Stream<SpeechEvent> listen() {
    _events?.close();
    final events = _events = StreamController<SpeechEvent>();
    _channel.setMethodCallHandler((call) async {
      if (events.isClosed) return;
      final text = '${call.arguments ?? ''}';
      switch (call.method) {
        case 'partial':
          events.add(SpeechEvent.partial(text));
        case 'final':
          events.add(SpeechEvent.done(text));
          await events.close();
        case 'failed':
          events.add(SpeechEvent.failed(text));
          await events.close();
      }
    });
    _channel.invokeMethod('start').catchError((Object _) {
      if (!events.isClosed) {
        events.add(const SpeechEvent.failed('unavailable'));
        events.close();
      }
    });
    return events.stream;
  }

  @override
  Future<void> stop() => _channel.invokeMethod('stop');

  @override
  Future<void> cancel() async {
    await _events?.close();
    _events = null;
    try {
      await _channel.invokeMethod('cancel');
    } on MissingPluginException {
      // not on a phone
    }
  }
}
