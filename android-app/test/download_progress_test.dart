import 'package:flutter_test/flutter_test.dart';
import 'package:prinotes/features/money/download_progress.dart';

const mb = 1024 * 1024;

void main() {
  test('with a known total it shows MB done, MB total and the percentage', () {
    const p = DownloadProgress(done: 412 * mb, total: 1648 * mb);
    expect(p.fraction, closeTo(0.25, 1e-9));
    expect(p.text, '412 MB of 1648 MB (25%)');
  });

  test('without a total it shows only what has arrived, with no fraction', () {
    const p = DownloadProgress(done: 3 * mb + mb ~/ 2, total: 0);
    expect(p.fraction, isNull);
    expect(p.text, '3.5 MB downloaded');
  });

  test('more arriving than announced never goes past 100%', () {
    const p = DownloadProgress(done: 20 * mb, total: 10 * mb);
    expect(p.fraction, 1.0);
    expect(p.text, '20 MB of 10 MB (100%)');
  });

  test('before anything arrives it is at zero', () {
    expect(const DownloadProgress(done: 0, total: 100 * mb).text, '0.0 MB of 100 MB (0%)');
  });
}
