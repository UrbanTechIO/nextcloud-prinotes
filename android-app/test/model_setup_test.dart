import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/download_progress.dart';
import 'package:prinotes/features/money/model_setup.dart';

class FakeModel implements ModelSource {
  String state = 'downloadable';
  final downloadDone = Completer<void>();
  int downloads = 0;
  int checks = 0;
  void Function(DownloadProgress)? report;

  @override
  Future<String> status() async {
    checks++;
    return state;
  }

  @override
  Future<void> download({void Function(DownloadProgress progress)? onProgress}) {
    downloads++;
    report = onProgress;
    return downloadDone.future;
  }
}

void main() {
  const every = Duration(seconds: 5);

  testWidgets('a model that is already there is ready at once, with no download', (tester) async {
    final m = FakeModel()..state = 'available';
    var ready = false;
    unawaited(prepareModel(m, pollEvery: every).then((_) => ready = true));
    await tester.pump();
    expect(ready, isTrue);
    expect(m.downloads, 0);
  });

  testWidgets('a download that never answers is still noticed as ready by checking the status', (tester) async {
    final m = FakeModel();
    var ready = false;
    unawaited(prepareModel(m, pollEvery: every).then((_) => ready = true));
    await tester.pump(every);
    expect(ready, isFalse);
    m.state = 'available'; // the phone finished on its own; the download call stays silent
    await tester.pump(every);
    expect(ready, isTrue);
    final checks = m.checks;
    await tester.pump(every * 3);
    expect(m.checks, checks, reason: 'checking stops once it is ready');
  });

  testWidgets('a download that finishes makes it ready', (tester) async {
    final m = FakeModel();
    var ready = false;
    unawaited(prepareModel(m, pollEvery: every).then((_) => ready = true));
    await tester.pump();
    m.state = 'available';
    m.downloadDone.complete();
    await tester.pump();
    expect(ready, isTrue);
  });

  testWidgets('progress is passed on', (tester) async {
    final m = FakeModel();
    final seen = <int>[];
    unawaited(prepareModel(m, pollEvery: every, onProgress: (p) => seen.add(p.done)));
    await tester.pump();
    m.report!(const DownloadProgress(done: 10, total: 100));
    expect(seen, [10]);
    m.state = 'available';
    await tester.pump(every);
  });

  testWidgets('a failed download is reported, unless the model turns out to be there', (tester) async {
    final m = FakeModel();
    Object? error;
    unawaited(prepareModel(m, pollEvery: every).catchError((Object e) => error = e));
    await tester.pump();
    m.downloadDone.completeError(Exception('error 606'));
    await tester.pump();
    expect('$error', contains('606'));

    final n = FakeModel();
    var ready = false;
    unawaited(prepareModel(n, pollEvery: every).then((_) => ready = true));
    await tester.pump();
    n.state = 'available';
    n.downloadDone.completeError(Exception('late error'));
    await tester.pump();
    expect(ready, isTrue);
  });

  testWidgets('a phone without the AI says so', (tester) async {
    final m = FakeModel()..state = 'unavailable';
    Object? error;
    unawaited(prepareModel(m, pollEvery: every).catchError((Object e) => error = e));
    await tester.pump();
    expect(error, isA<ModelUnavailable>());
  });

  testWidgets('a download already running is not an error and is waited for', (tester) async {
    final m = FakeModel()..state = 'downloading';
    var ready = false;
    unawaited(prepareModel(m, pollEvery: every).then((_) => ready = true));
    await tester.pump(every * 4);
    expect(ready, isFalse);
    m.state = 'available';
    await tester.pump(every);
    expect(ready, isTrue);
  });
}
