import '../../services/training_storage_service.dart';

/// Saves the end of a training run under [key].
///
/// Marks the game as last played (so the hub opens on it) and, when
/// [ranked], adds [score] to the leaderboard. Returns the 1-based rank, or
/// null if the run was not ranked or did not place. Everything is written in
/// one save: never two concurrent writes to the same file.
Future<int?> recordTrainingRun(
  TrainingStorageService storage, {
  required String key,
  required TrainingScore score,
  required bool ranked,
  int Function(TrainingScore, TrainingScore)? compareFn,
}) async {
  storage.setLastPlayedKey(key);
  if (ranked) return storage.addScore(key, score, compareFn: compareFn);
  await storage.save();
  return null;
}
