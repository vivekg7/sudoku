import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sudoku_core/sudoku_core.dart';

import 'json_file_store.dart';

/// Counts from applying an import to the stats and puzzle stores.
typedef StorageImportResult = ({int gamesAdded, int puzzlesAdded});

/// Handles persistence of stats and saved puzzles to local JSON files.
class StorageService extends ChangeNotifier {
  static const statsFileName = 'sudoku_stats.json';
  static const puzzlesFileName = 'sudoku_puzzles.json';

  late final Directory directory;
  late final JsonFileStore _statsFile;
  late final JsonFileStore _puzzlesFile;

  StatsStore stats = StatsStore();
  PuzzleStore puzzles = PuzzleStore();

  /// Loads both files from [directory] (the app documents directory by
  /// default).
  Future<void> init({Directory? directory}) async {
    this.directory = directory ?? await getApplicationDocumentsDirectory();
    _statsFile = JsonFileStore(this.directory, statsFileName);
    _puzzlesFile = JsonFileStore(this.directory, puzzlesFileName);
    final (loadedStats, loadedPuzzles) = await (
      _statsFile.load(
        StatsStore.fromJson,
        isPartial: (s) => s.skippedRecords > 0,
      ),
      _puzzlesFile.load(
        PuzzleStore.fromJson,
        isPartial: (p) => p.skippedRecords > 0,
      ),
    ).wait;
    stats = loadedStats ?? StatsStore();
    puzzles = loadedPuzzles ?? PuzzleStore();
    // Files from before the limits existed may hold more than allowed.
    puzzles.enforceLimits();
  }

  /// Data files that could not be fully read at startup and were set aside.
  List<String> get quarantinedFiles => [
    ?_statsFile.quarantinedPath,
    ?_puzzlesFile.quarantinedPath,
  ];

  /// Completes when every pending write has reached disk.
  Future<void> flush() =>
      Future.wait([_statsFile.flush(), _puzzlesFile.flush()]);

  // -- Stats --

  Future<void> recordGame(GameStats gameStats) async {
    stats.record(gameStats);
    notifyListeners();
    await _saveStats();
  }

  Future<bool> _saveStats() => _statsFile.write(stats.toJson());

  // -- Puzzles --

  /// Saves the progress of a game in play, keeping its bookmark if the
  /// stored entry has one.
  Future<void> savePuzzle(PuzzleEntry entry) async {
    puzzles.saveProgress(entry);
    notifyListeners();
    await _savePuzzles();
  }

  /// The game for [id] was solved or analyzed: drop a plain save, reset a
  /// bookmarked one for replay.
  Future<void> finishPuzzle(String id) async {
    if (puzzles.load(id) == null) return;
    puzzles.finish(id);
    notifyListeners();
    await _savePuzzles();
  }

  /// Deletes a saved puzzle. Pass [abandoned] to record the deletion of a
  /// game in progress in the stats.
  Future<void> removePuzzle(String id, {GameStats? abandoned}) async {
    puzzles.remove(id);
    if (abandoned != null) stats.record(abandoned);
    notifyListeners();
    await Future.wait([_savePuzzles(), if (abandoned != null) _saveStats()]);
  }

  /// Toggles a bookmark. Returns false when the bookmark limit refused it.
  Future<bool> toggleBookmark(String id) async {
    final changed = puzzles.toggleBookmark(id);
    if (changed) {
      notifyListeners();
      await _savePuzzles();
    }
    return changed;
  }

  Future<bool> _savePuzzles() => _puzzlesFile.write(puzzles.toJson());

  // -- Export / Import --

  /// Applies imported stats and puzzles. With [replace] the current data is
  /// discarded; otherwise games are added by id and puzzles merged by id
  /// (newer save wins).
  Future<StorageImportResult> applyImport(
    DataExport data, {
    required bool replace,
  }) async {
    final int gamesAdded;
    final int puzzlesAdded;
    if (replace) {
      stats = data.stats;
      puzzles = data.puzzles..enforceLimits();
      gamesAdded = stats.games.length;
      puzzlesAdded = puzzles.entries.length;
    } else {
      gamesAdded = stats.merge(data.stats);
      puzzlesAdded = puzzles.merge(data.puzzles);
    }
    notifyListeners();
    await Future.wait([_saveStats(), _savePuzzles()]);
    return (gamesAdded: gamesAdded, puzzlesAdded: puzzlesAdded);
  }

  String exportData() =>
      DataExport(stats: stats, puzzles: puzzles).toJsonString();

  Future<void> importData(String jsonString) async {
    await applyImport(DataExport.fromJsonString(jsonString), replace: true);
  }
}
