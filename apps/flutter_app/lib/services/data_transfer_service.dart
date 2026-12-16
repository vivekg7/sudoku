import 'dart:io';
import 'dart:isolate';

import 'package:sudoku_core/sudoku_core.dart';

import 'settings_service.dart';
import 'storage_service.dart';
import 'training_storage_service.dart';

/// How an import combines with the data already on the device.
enum ImportMode {
  /// Add games by id, merge saved puzzles and leaderboards; keep settings.
  merge,

  /// Discard current stats and puzzles, and settings and leaderboards when
  /// the file carries them, in favour of the file's.
  replace,
}

/// A parsed export file, ready to show the player before importing.
class ImportPreview {
  final DataExport data;

  const ImportPreview(this.data);

  int get games => data.stats.games.length;
  int get puzzles => data.puzzles.entries.length;
  int get bookmarks => data.puzzles.bookmarked.length;
  int get skippedRecords => data.skippedRecords;
  bool get hasSettings => data.settings != null;

  /// Training scores in the file.
  int get trainingScores =>
      data.training?.entries
          .where((e) => !e.key.startsWith('_') && e.value is List)
          .fold<int>(0, (n, e) => n + (e.value as List).length) ??
      0;
}

/// What an import changed.
typedef ImportSummary = ({
  int gamesAdded,
  int puzzlesAdded,
  int trainingScores,
  bool settingsApplied,
  String? backupPath,
});

/// Moves all user data in and out of the app as one JSON file: stats,
/// saved puzzles, preferences and training leaderboards.
///
/// Every import first writes the current data to a backup file, so a
/// mistaken import (above all a Replace) can be undone with
/// [restoreBackup].
class DataTransferService {
  final StorageService storage;
  final SettingsService settings;
  final TrainingStorageService training;

  DataTransferService({
    required this.storage,
    required this.settings,
    required this.training,
  });

  /// Folder (inside the data directory) holding pre-import backups.
  static const backupFolder = 'backups';

  /// Backups kept; older ones are deleted when a new one is written.
  static const maxBackups = 3;

  Directory get _backupDir => Directory(
    '${storage.directory.path}${Platform.pathSeparator}$backupFolder',
  );

  /// All data as an export file's contents.
  String exportJson() => DataExport(
    stats: storage.stats,
    puzzles: storage.puzzles,
    settings: settings.toJson(),
    training: training.toJson(),
  ).toJsonString();

  /// Parses an export file in a background isolate.
  ///
  /// Throws [DataImportException] with a message for the player when the
  /// file is not an export or comes from a newer app.
  Future<ImportPreview> readImport(String text) async =>
      ImportPreview(await _parseInBackground(text));

  // Static so the isolate closure cannot capture `this`.
  static Future<DataExport> _parseInBackground(String text) =>
      Isolate.run(() => DataExport.fromJsonString(text));

  /// Applies [preview] after backing up the current data (unless [backup]
  /// is false, as when restoring a backup).
  Future<ImportSummary> import(
    ImportPreview preview,
    ImportMode mode, {
    bool backup = true,
  }) async {
    final backupPath = backup ? await _writeBackup() : null;
    final replace = mode == ImportMode.replace;
    final data = preview.data;

    final result = await storage.applyImport(data, replace: replace);
    final trainingJson = data.training;
    final trainingScores = trainingJson == null
        ? 0
        : await training.importJson(trainingJson, replace: replace);
    final settingsJson = data.settings;
    final applySettings = replace && settingsJson != null;
    if (applySettings) await settings.applyJson(settingsJson);

    return (
      gamesAdded: result.gamesAdded,
      puzzlesAdded: result.puzzlesAdded,
      trainingScores: trainingScores,
      settingsApplied: applySettings,
      backupPath: backupPath,
    );
  }

  /// The most recent pre-import backup, if any.
  File? get latestBackup {
    final backups = _backups();
    return backups.isEmpty ? null : backups.last;
  }

  /// Replaces all data with the contents of [backup].
  Future<ImportSummary> restoreBackup(File backup) async {
    final preview = await readImport(await backup.readAsString());
    return import(preview, ImportMode.replace, backup: false);
  }

  Future<String> _writeBackup() async {
    final dir = _backupDir;
    await dir.create(recursive: true);
    // Colons are not allowed in Windows file names; the ISO form keeps
    // name order equal to time order.
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final file = File(
      '${dir.path}${Platform.pathSeparator}pre_import_$stamp.json',
    );
    await file.writeAsString(exportJson(), flush: true);

    final backups = _backups();
    if (backups.length > maxBackups) {
      for (final old in backups.sublist(0, backups.length - maxBackups)) {
        await old.delete();
      }
    }
    return file.path;
  }

  /// Backups, oldest first.
  List<File> _backups() {
    final dir = _backupDir;
    if (!dir.existsSync()) return [];
    return dir
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last.startsWith('pre_import_'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }
}
