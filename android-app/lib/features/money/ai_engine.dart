import 'package:flutter/services.dart';

import 'download_progress.dart';
import 'speak_sheet.dart';

/// The phone's on-device AI (Gemini Nano). See AiChannel.kt.
class AiEngine implements MoneyBrain {
  static const _channel = MethodChannel('prinotes/ai');

  /// 'available', 'downloadable', 'downloading' or 'unavailable'.
  @override
  Future<String> status() async => await _channel.invokeMethod<String>('status') ?? 'unavailable';

  /// Downloads the model, reporting progress as it arrives. Finishes when it is done; throws if it fails.
  @override
  Future<void> download({void Function(DownloadProgress progress)? onProgress}) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') {
        final a = call.arguments as Map;
        onProgress?.call(DownloadProgress(done: (a['done'] as num).toInt(), total: (a['total'] as num).toInt()));
      }
    });
    try {
      await _channel.invokeMethod('download');
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  Future<String> modelName() async => await _channel.invokeMethod<String>('modelName') ?? '';
  @override
  Future<String> generate(String prompt) async =>
      await _channel.invokeMethod<String>('generate', {'prompt': prompt}) ?? '';
}
