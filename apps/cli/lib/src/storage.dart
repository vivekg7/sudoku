import 'dart:convert';
import 'dart:io';

import 'package:sudoku_core/sudoku_core.dart';

/// File names the CLI used before 1.7, in whatever directory it was run
/// from.
const legacySaveFileName = 'sudoku_save.json';
const legacyStatsFileName = 'sudoku_save.json_stats.json';

/// A save or stats file that exists but can't be read.
class StorageException implements Exception {
  final String message;
  StorageException(this.message);

  @override
  String toString() => message;
}

/// Where the CLI keeps its data for the current user:
///
/// * Linux and other Unixes: `$XDG_DATA_HOME/sudoku`, defaulting to
///   `~/.local/share/sudoku`
/// * macOS: `~/Library/Application Support/sudoku`
/// * Windows: `%APPDATA%\sudoku`
///
/// [environment] and [operatingSystem] default to the current process's;
/// tests pass their own. Throws [StorageException] if the variables needed
/// are missing.
String resolveDataDir({
  Map<String, String>? environment,
  String? operatingSystem,
}) {
  final env = environment ?? Platform.environment;
  final os = operatingSystem ?? Platform.operatingSystem;

  String require(String name) {
    final value = env[name];
    if (value == null || value.isEmpty) {
      throw StorageException(
        'Cannot find a data directory: \$$name is not set. '
        'Use --save-file to choose where to save.',
      );
    }
    return value;
  }

  switch (os) {
    case 'windows':
      final appData = env['APPDATA'];
      if (appData != null && appData.isNotEmpty) return '$appData\\sudoku';
      return '${require('USERPROFILE')}\\AppData\\Roaming\\sudoku';
    case 'macos':
      return '${require('HOME')}/Library/Application Support/sudoku';
    default:
      // The XDG spec says relative values must be ignored.
      final xdg = env['XDG_DATA_HOME'];
      if (xdg != null && xdg.startsWith('/')) return '$xdg/sudoku';
      return '${require('HOME')}/.local/share/sudoku';
  }
}

/// Writes [contents] to [path] so that readers see either the old file or
/// the complete new one, never a half-written file: the data goes to a
/// temporary file in the same directory, which then replaces [path].
void writeFileAtomically(String path, String contents) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  final temp = File('$path.tmp');
  temp.writeAsStringSync(contents, flush: true);
  temp.renameSync(path);
}

/// A saved game as read back from disk.
class SavedGame {
  final PuzzleEntry entry;
  SavedGame(this.entry);

  Puzzle get puzzle => entry.puzzle;

  /// e.g. "Hard, 12:34 played".
  String get summary =>
      '${puzzle.difficulty.label}, ${formatSeconds(entry.elapsedSeconds)} '
      'played';

  /// Whether [other] is the same puzzle (same givens) as this save.
  bool isSamePuzzle(Puzzle other) =>
      other.initialBoard.toFlatString() == puzzle.initialBoard.toFlatString();
}

/// The single save slot and the stats file.
class Storage {
  final String savePath;
  final String statsPath;

  Storage({required this.savePath, required this.statsPath});

  /// Storage in [dataDir], with the save at [savePath] if given.
  factory Storage.inDataDir(String dataDir, {String? savePath}) => Storage(
    savePath: savePath ?? _join(dataDir, 'save.json'),
    statsPath: _join(dataDir, 'stats.json'),
  );

  bool get hasSave => File(savePath).existsSync();

  /// The saved game, or null if there is none. Throws [StorageException]
  /// if the file is unreadable.
  SavedGame? readSave() {
    final json = _readJson(savePath, 'saved game');
    if (json == null) return null;
    try {
      return SavedGame(PuzzleEntry.fromJson(json));
    } catch (e) {
      throw StorageException('The saved game in $savePath is damaged ($e).');
    }
  }

  /// Saves [puzzle] with the progress made so far, replacing any save.
  void writeSave(
    Puzzle puzzle, {
    required int elapsedSeconds,
    Map<HintLevel, int> hintsByLevel = const {},
    Map<StrategyType, int> hintsByStrategy = const {},
    int mistakeCount = 0,
  }) {
    final entry = PuzzleEntry(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      puzzle: puzzle,
      elapsedSeconds: elapsedSeconds,
      hintsByLevel: hintsByLevel,
      hintsByStrategy: hintsByStrategy,
      mistakeCount: mistakeCount,
    );
    writeFileAtomically(savePath, _encoder.convert(entry.toJson()));
  }

  void deleteSave() {
    final file = File(savePath);
    if (file.existsSync()) file.deleteSync();
  }

  /// Accumulated stats (empty if none recorded yet). Throws
  /// [StorageException] if the file is unreadable.
  StatsStore readStats() {
    final json = _readJson(statsPath, 'stats');
    if (json == null) return StatsStore();
    try {
      return StatsStore.fromJson(json);
    } catch (e) {
      throw StorageException('The stats file $statsPath is damaged ($e).');
    }
  }

  /// Adds [stats] to the stats file. Throws [StorageException], leaving the
  /// file untouched, if the existing file can't be read.
  void recordStats(GameStats stats) {
    final store = readStats()..record(stats);
    writeFileAtomically(statsPath, _encoder.convert(store.toJson()));
  }

  /// Moves save and stats files left in [fromDir] by older versions into
  /// this storage, unless there is already data here. Returns one message
  /// per file found, for the user.
  List<String> migrateLegacyFiles(String fromDir) => [
    ?_migrate(_join(fromDir, legacySaveFileName), savePath, 'saved game'),
    ?_migrate(_join(fromDir, legacyStatsFileName), statsPath, 'stats'),
  ];

  static String? _migrate(String from, String to, String what) {
    final source = File(from);
    if (!source.existsSync()) return null;
    if (File(to).existsSync()) {
      return 'Found an old $what file at $from but kept the one in $to; '
          'delete the old file once you no longer need it.';
    }
    File(to).parent.createSync(recursive: true);
    try {
      source.renameSync(to);
    } on FileSystemException {
      // Different file systems: copy, then remove the original.
      source.copySync(to);
      source.deleteSync();
    }
    return 'Moved your $what from $from to $to.';
  }

  static Map<String, dynamic>? _readJson(String path, String what) {
    final file = File(path);
    if (!file.existsSync()) return null;
    try {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } on Exception catch (e) {
      throw StorageException('Could not read the $what file $path ($e).');
    } on TypeError {
      throw StorageException('The $what file $path is not in the right form.');
    }
  }

  static const _encoder = JsonEncoder.withIndent('  ');

  static String _join(String dir, String name) =>
      dir.endsWith(Platform.pathSeparator) || dir.endsWith('/')
      ? '$dir$name'
      : '$dir${Platform.pathSeparator}$name';
}

/// Formats [seconds] as MM:SS.
String formatSeconds(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
