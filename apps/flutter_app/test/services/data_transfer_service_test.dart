import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/data_transfer_service.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/services/training_storage_service.dart';
import 'package:sudoku_core/sudoku_core.dart';

const _solvedFlat =
    '534678912672195348198342567859761423426853791713924856961537284287419635345286179';
const _partialFlat =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

PuzzleEntry _entry(String id, {bool bookmarked = false, DateTime? savedAt}) =>
    PuzzleEntry(
      id: id,
      puzzle: Puzzle(
        initialBoard: Board.fromString(_partialFlat),
        solution: Board.fromString(_solvedFlat),
        board: Board.fromString(_partialFlat),
        difficulty: Difficulty.medium,
      ),
      bookmarked: bookmarked,
      savedAt: savedAt,
    );

GameStats _game(String id) => GameStats(
  id: id,
  difficulty: Difficulty.medium,
  solveTimeSeconds: 100,
  completed: true,
  playedAt: DateTime(2026, 1, 1),
);

final _rushKey = TrainingStorageService.numberRushKey(NumberRushMode.quick);

/// One device's worth of services in its own directory.
class _Device {
  final Directory dir;
  final storage = StorageService();
  final settings = SettingsService();
  final training = TrainingStorageService();
  late final transfer = DataTransferService(
    storage: storage,
    settings: settings,
    training: training,
  );

  _Device(this.dir);

  Future<void> init() async {
    await storage.init(directory: dir);
    await settings.init(directory: dir);
    await training.init(directory: dir);
  }
}

void main() {
  late Directory root;
  late _Device phone;
  late _Device tablet;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('data_transfer_');
    phone = _Device(Directory('${root.path}/phone')..createSync());
    tablet = _Device(Directory('${root.path}/tablet')..createSync());
    await phone.init();
    await tablet.init();

    await phone.storage.recordGame(_game('shared'));
    await phone.storage.recordGame(_game('phone-only'));
    phone.storage.puzzles.save(_entry('p1', bookmarked: true));
    phone.settings.setAppColor(AppColor.purple);
    await phone.training.addScore(
      _rushKey,
      TrainingScore(streak: 9, totalTimeMs: 900, playedAt: DateTime(2026)),
    );

    await tablet.storage.recordGame(_game('shared'));
    await tablet.storage.recordGame(_game('tablet-only'));
    tablet.storage.puzzles.save(_entry('t1'));
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('export carries stats, puzzles, settings and training', () async {
    final preview = await tablet.transfer.readImport(
      phone.transfer.exportJson(),
    );

    expect(preview.games, 2);
    expect(preview.puzzles, 1);
    expect(preview.bookmarks, 1);
    expect(preview.trainingScores, 1);
    expect(preview.hasSettings, isTrue);
    expect(preview.skippedRecords, 0);
  });

  test('merge adds by id and keeps local data and settings', () async {
    final preview = await tablet.transfer.readImport(
      phone.transfer.exportJson(),
    );
    final summary = await tablet.transfer.import(preview, ImportMode.merge);

    expect(summary.gamesAdded, 1);
    expect(summary.puzzlesAdded, 1);
    expect(summary.settingsApplied, isFalse);
    expect(tablet.storage.stats.games.map((g) => g.id).toSet(), {
      'shared',
      'phone-only',
      'tablet-only',
    });
    expect(tablet.storage.puzzles.load('t1'), isNotNull);
    expect(tablet.storage.puzzles.load('p1')!.bookmarked, isTrue);
    expect(tablet.training.getBest(_rushKey)!.streak, 9);
    expect(tablet.settings.appColor, AppColor.blue);
  });

  test('replace swaps everything, including settings', () async {
    final preview = await tablet.transfer.readImport(
      phone.transfer.exportJson(),
    );
    final summary = await tablet.transfer.import(preview, ImportMode.replace);

    expect(summary.settingsApplied, isTrue);
    expect(tablet.storage.stats.games.map((g) => g.id), [
      'shared',
      'phone-only',
    ]);
    expect(tablet.storage.puzzles.load('t1'), isNull);
    expect(tablet.settings.appColor, AppColor.purple);

    // And it reached disk.
    await tablet.storage.flush();
    final reopened = StorageService();
    await reopened.init(directory: tablet.dir);
    expect(reopened.stats.games, hasLength(2));
  });

  test('import backs up first, and the backup restores', () async {
    expect(tablet.transfer.latestBackup, isNull);
    final preview = await tablet.transfer.readImport(
      phone.transfer.exportJson(),
    );
    final summary = await tablet.transfer.import(preview, ImportMode.replace);

    final backup = tablet.transfer.latestBackup;
    expect(backup, isNotNull);
    expect(backup!.path, summary.backupPath);

    await tablet.transfer.restoreBackup(backup);
    expect(tablet.storage.stats.games.map((g) => g.id), [
      'shared',
      'tablet-only',
    ]);
    expect(tablet.storage.puzzles.load('t1'), isNotNull);
    expect(tablet.settings.appColor, AppColor.blue);
  });

  test('only the newest backups are kept', () async {
    final preview = await tablet.transfer.readImport(
      phone.transfer.exportJson(),
    );
    for (var i = 0; i < DataTransferService.maxBackups + 2; i++) {
      await tablet.transfer.import(preview, ImportMode.merge);
      // Backup names carry a timestamp; keep them distinct.
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    final backups = Directory(
      '${tablet.dir.path}/${DataTransferService.backupFolder}',
    ).listSync();
    expect(backups, hasLength(DataTransferService.maxBackups));
  });

  test('a file from a newer app is rejected with a clear message', () {
    final newer = jsonEncode({
      'version': DataExport.currentVersion + 1,
      'stats': {'games': <Object?>[]},
      'puzzles': {'entries': <Object?>[]},
    });
    expect(
      tablet.transfer.readImport(newer),
      throwsA(
        isA<DataImportException>().having(
          (e) => e.message,
          'message',
          contains('newer version'),
        ),
      ),
    );
  });

  test('malformed files are rejected without touching data', () async {
    for (final bad in ['', '{', '{"photos": []}', '[]']) {
      await expectLater(
        tablet.transfer.readImport(bad),
        throwsA(isA<DataImportException>()),
      );
    }
    expect(tablet.storage.stats.games, hasLength(2));
    expect(tablet.transfer.latestBackup, isNull);
  });

  test('a version 1 export (no settings or training) still merges', () async {
    final v1 = jsonEncode({
      'version': 1,
      'exportedAt': '2026-01-01T10:00:00.000',
      'stats': {
        'games': [
          {
            'id': 'old',
            'difficulty': 'easy',
            'solveTimeSeconds': 60,
            'completed': true,
            'hintsByLevel': <String, int>{},
            'hintsByStrategy': <String, int>{},
            'playedAt': '2026-01-01T09:00:00.000',
          },
        ],
      },
      'puzzles': {'entries': <Object?>[]},
    });
    final preview = await tablet.transfer.readImport(v1);
    expect(preview.hasSettings, isFalse);
    expect(preview.trainingScores, 0);

    await tablet.transfer.import(preview, ImportMode.replace);
    expect(tablet.storage.stats.games.single.id, 'old');
    // Sections missing from the file are left alone.
    expect(tablet.settings.appColor, AppColor.blue);
  });
}
