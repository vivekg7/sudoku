import 'dart:convert';

import 'json_helpers.dart';
import 'puzzle_store.dart';
import 'stats_store.dart';

/// Why an export file could not be imported. [message] is written for the
/// player.
class DataImportException implements Exception {
  final String message;

  const DataImportException(this.message);

  @override
  String toString() => message;
}

/// Combines all user data into a single exportable/importable format.
///
/// Stats and saved puzzles are modelled here. App preferences and training
/// leaderboards belong to the app, so they travel as opaque JSON maps that
/// the app serialises and validates itself.
class DataExport {
  /// The export format this code writes and the newest it can read.
  ///
  /// - 1: stats and puzzles (v1.0 - v1.6).
  /// - 2: adds settings, training leaderboards, UTC timestamps and an
  ///   explicit completion type on every game.
  static const currentVersion = 2;

  final StatsStore stats;
  final PuzzleStore puzzles;

  /// App preferences, or null when the file carries none (format 1).
  final Map<String, dynamic>? settings;

  /// Training leaderboards, or null when the file carries none (format 1).
  final Map<String, dynamic>? training;

  /// Format version the data was read from ([currentVersion] when built in
  /// memory).
  final int version;

  /// When the file was exported, if known.
  final DateTime? exportedAt;

  DataExport({
    required this.stats,
    required this.puzzles,
    this.settings,
    this.training,
    this.version = currentVersion,
    this.exportedAt,
  });

  /// Records in the source that could not be read and were left out.
  int get skippedRecords => stats.skippedRecords + puzzles.skippedRecords;

  /// Serialises all data to a JSON string.
  String toJsonString() {
    final data = {
      'version': currentVersion,
      'exportedAt': timestampToJson(exportedAt ?? DateTime.now()),
      'stats': stats.toJson(),
      'puzzles': puzzles.toJson(),
      'settings': ?settings,
      'training': ?training,
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Deserialises all data from a JSON string.
  ///
  /// Throws [DataImportException] when the text is not a Sudoku export or
  /// comes from a newer app that wrote a format this code does not know.
  /// Individual unreadable records are skipped and counted in
  /// [skippedRecords] instead.
  factory DataExport.fromJsonString(String jsonString) {
    final Object? data;
    try {
      data = jsonDecode(jsonString);
    } on FormatException {
      throw const DataImportException('This file is not valid JSON.');
    }
    if (data is! Map<String, dynamic> ||
        (data['stats'] == null && data['puzzles'] == null)) {
      throw const DataImportException('This file is not a Sudoku data export.');
    }
    final version = data['version'];
    if (version is! int || version < 1) {
      throw const DataImportException(
        'This file is not a Sudoku data export (missing format version).',
      );
    }
    if (version > currentVersion) {
      throw DataImportException(
        'This file was exported by a newer version of Sudoku '
        '(format $version). Update the app to import it.',
      );
    }

    final stats = data['stats'];
    final puzzles = data['puzzles'];
    final settings = data['settings'];
    final training = data['training'];
    return DataExport(
      stats: stats is Map<String, dynamic>
          ? StatsStore.fromJson(stats)
          : StatsStore(),
      puzzles: puzzles is Map<String, dynamic>
          ? PuzzleStore.fromJson(puzzles)
          : PuzzleStore(),
      settings: settings is Map<String, dynamic> ? settings : null,
      training: training is Map<String, dynamic> ? training : null,
      version: version,
      exportedAt: timestampFromJson(data['exportedAt']),
    );
  }
}
