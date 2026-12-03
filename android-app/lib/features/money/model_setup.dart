import 'dart:async';

import 'download_progress.dart';

/// Where the AI model comes from (the phone's AI service; a fake one in tests).
abstract class ModelSource {
  /// 'available', 'downloadable', 'downloading' or 'unavailable'.
  Future<String> status();
  Future<void> download({void Function(DownloadProgress progress)? onProgress});
}

/// This phone cannot run the AI.
class ModelUnavailable implements Exception {
  @override
  String toString() => 'This phone does not offer the on-device AI.';
}

/// Finishes when the model is ready to use, downloading it if needed.
///
/// The download call of Google's library can stay silent for good even though the phone finishes the job, so
/// the status is also checked every [pollEvery]; whichever says "ready" first wins. Throws [ModelUnavailable],
/// or the download's error when the model is still not there.
Future<void> prepareModel(
  ModelSource model, {
  void Function(DownloadProgress progress)? onProgress,
  Duration pollEvery = const Duration(seconds: 5),
}) async {
  final first = await model.status();
  if (first == 'available') return;
  if (first == 'unavailable') throw ModelUnavailable();

  final done = Completer<void>();
  Timer? timer;
  void finish([Object? error]) {
    if (done.isCompleted) return;
    timer?.cancel();
    error == null ? done.complete() : done.completeError(error);
  }

  Future<bool> ready() async {
    try {
      return await model.status() == 'available';
    } catch (_) {
      return false;
    }
  }

  var checking = false;
  timer = Timer.periodic(pollEvery, (_) async {
    if (checking) return;
    checking = true;
    if (await ready()) finish();
    checking = false;
  });

  unawaited(model.download(onProgress: onProgress).then<void>(
    (_) async {
      if (await ready()) finish(); // otherwise keep checking
    },
    onError: (Object e) async => finish(await ready() ? null : e),
  ));

  return done.future;
}
