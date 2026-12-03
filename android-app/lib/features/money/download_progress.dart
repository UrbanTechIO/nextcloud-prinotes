/// How far the one-time download of the phone's AI model is. [total] is 0 when the phone did not say.
class DownloadProgress {
  final int done;
  final int total;
  const DownloadProgress({required this.done, required this.total});

  /// 0 to 1, or null when the total is unknown.
  double? get fraction => total > 0 ? (done / total).clamp(0.0, 1.0).toDouble() : null;

  static String _mb(int bytes) {
    final v = bytes / (1024 * 1024);
    return v < 10 ? v.toStringAsFixed(1) : v.toStringAsFixed(0);
  }

  String get text {
    final f = fraction;
    if (f == null) return '${_mb(done)} MB downloaded';
    return '${_mb(done)} MB of ${_mb(total)} MB (${(f * 100).floor()}%)';
  }
}
