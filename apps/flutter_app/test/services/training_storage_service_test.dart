import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/training_storage_service.dart';

TrainingScore _score(int streak, int ms, {int minute = 0}) => TrainingScore(
  streak: streak,
  totalTimeMs: ms,
  playedAt: DateTime(2026, 1, 1, 12, minute),
);

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('training_storage_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<TrainingStorageService> open() async {
    final service = TrainingStorageService();
    await service.init(directory: dir);
    return service;
  }

  final rushKey = TrainingStorageService.numberRushKey(NumberRushMode.chill);
  final bullsKey = TrainingStorageService.bullsAndCowsKey(
    BullsAndCowsMode.chill,
  );

  group('addScore ranking', () {
    test('higher streak wins, then faster time', () async {
      final storage = await open();
      expect(await storage.addScore(rushKey, _score(5, 9000)), 1);
      expect(await storage.addScore(rushKey, _score(8, 9000)), 1);
      expect(await storage.addScore(rushKey, _score(5, 4000)), 2);

      expect(storage.getLeaderboard(rushKey).map((s) => s.streak), [8, 5, 5]);
      expect(storage.getLeaderboard(rushKey)[1].totalTimeMs, 4000);
    });

    test('Bulls & Cows ranks fewer guesses first by default', () async {
      final storage = await open();
      await storage.addScore(bullsKey, _score(7, 1000));
      expect(await storage.addScore(bullsKey, _score(4, 5000)), 1);
      expect(await storage.addScore(bullsKey, _score(4, 2000)), 1);

      expect(storage.getBest(bullsKey)!.streak, 4);
      expect(storage.getLeaderboard(bullsKey).last.streak, 7);
    });

    test('keeps the top ten and reports runs that miss the board', () async {
      final storage = await open();
      for (var i = 1; i <= 10; i++) {
        await storage.addScore(rushKey, _score(10 + i, 1000));
      }
      expect(await storage.addScore(rushKey, _score(1, 1000)), isNull);
      expect(storage.getLeaderboard(rushKey), hasLength(10));
      expect(await storage.addScore(rushKey, _score(99, 1000)), 1);
      expect(storage.getLeaderboard(rushKey).last.streak, 12);
    });
  });

  test('scores and last played key survive a restart in UTC', () async {
    final storage = await open();
    storage.setLastPlayedKey(bullsKey);
    await storage.addScore(bullsKey, _score(3, 1500));
    await storage.flush();

    final raw = jsonDecode(
      File('${dir.path}/${TrainingStorageService.fileName}').readAsStringSync(),
    ) as Map<String, dynamic>;
    final entry = (raw[bullsKey] as List).single as Map<String, dynamic>;
    expect(entry['playedAt'], endsWith('Z'));

    final reopened = await open();
    expect(reopened.lastPlayedKey, bullsKey);
    expect(reopened.getBest(bullsKey)!.playedAt, DateTime(2026, 1, 1, 12));
  });

  test('malformed scores are skipped, legacy files still load', () async {
    File('${dir.path}/${TrainingStorageService.fileName}').writeAsStringSync(
      jsonEncode({
        '_lastPlayedMode': 'quick',
        rushKey: [
          {'streak': 4, 'totalTimeMs': 100, 'playedAt': '2026-01-01T10:00:00'},
          {'streak': 'many'},
        ],
        'spotThePattern_quick': 'not a list',
      }),
    );
    final storage = await open();

    expect(storage.getLeaderboard(rushKey), hasLength(1));
    expect(
      storage.lastPlayedKey,
      TrainingStorageService.numberRushKey(NumberRushMode.quick),
    );
    // The original was copied aside because two items were dropped.
    expect(storage.quarantinedFiles, hasLength(1));
  });

  group('importJson', () {
    test('merge de-duplicates and keeps the best ten', () async {
      final storage = await open();
      await storage.addScore(rushKey, _score(5, 1000, minute: 1));
      final export = (await open()).toJson()
        ..[rushKey] = [
          _score(5, 1000, minute: 1).toJson(), // same run
          _score(9, 1000, minute: 2).toJson(),
        ];

      final read = await storage.importJson(export, replace: false);

      expect(read, 2);
      expect(storage.getLeaderboard(rushKey).map((s) => s.streak), [9, 5]);
    });

    test('merge ranks Bulls & Cows lower-is-better', () async {
      final storage = await open();
      await storage.addScore(bullsKey, _score(6, 1000));
      await storage.importJson({
        bullsKey: [_score(3, 1000, minute: 5).toJson()],
      }, replace: false);
      expect(storage.getBest(bullsKey)!.streak, 3);
    });

    test('replace drops existing boards', () async {
      final storage = await open();
      await storage.addScore(rushKey, _score(5, 1000));
      await storage.importJson({
        bullsKey: [_score(3, 1000).toJson()],
      }, replace: true);

      expect(storage.getLeaderboard(rushKey), isEmpty);
      expect(storage.getLeaderboard(bullsKey), hasLength(1));
    });
  });
}
