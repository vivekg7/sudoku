/// Formats a run duration for training results and leaderboards:
/// `12.3s` under a minute, `2m 5s` from then on.
String formatTrainingTime(int ms) {
  if (ms < 60000) return '${(ms / 1000).toStringAsFixed(1)}s';
  // Round to whole seconds before splitting, so 119.6s reads "2m 0s" rather
  // than "1m 60s".
  final totalSeconds = (ms / 1000).round();
  return '${totalSeconds ~/ 60}m ${totalSeconds % 60}s';
}
