import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  group('StatsStore', () {
    late StatsStore store;

    GameStats makeGame({
      String id = 'g',
      Difficulty difficulty = Difficulty.beginner,
      int time = 100,
      bool completed = true,
      CompletionType? type,
      DateTime? playedAt,
    }) => GameStats(
      id: id,
      difficulty: difficulty,
      solveTimeSeconds: time,
      completed: completed,
      completionType: type,
      playedAt: playedAt ?? DateTime(2026),
    );

    setUp(() {
      store = StatsStore();
    });

    test('starts empty', () {
      expect(store.games, isEmpty);
      expect(store.all.totalGames, 0);
      expect(store.all.bestSolveTime, isNull);
    });

    test('all and forDifficulty aggregate over the right games', () {
      store.record(makeGame(id: '1', difficulty: Difficulty.easy));
      store.record(
        makeGame(id: '2', difficulty: Difficulty.hard, completed: false),
      );
      store.record(makeGame(id: '3', difficulty: Difficulty.easy));

      expect(store.all.totalGames, 3);
      expect(store.all.completedGames, 2);
      expect(store.forDifficulty(Difficulty.easy).totalGames, 2);
      expect(store.forDifficulty(Difficulty.hard).completedGames, 0);
    });

    test('games stay oldest first even when recorded out of order', () {
      store.record(makeGame(id: 'b', playedAt: DateTime(2026, 2)));
      store.record(makeGame(id: 'a', playedAt: DateTime(2026, 1)));
      store.record(makeGame(id: 'c', playedAt: DateTime(2026, 3)));

      expect(store.games.map((g) => g.id), ['a', 'b', 'c']);
    });

    test('equal timestamps keep recording order', () {
      for (var i = 0; i < 40; i++) {
        store.record(makeGame(id: '$i'));
      }
      // Force a re-sort with one out-of-order game.
      store.record(makeGame(id: 'early', playedAt: DateTime(2025)));

      expect(store.games.first.id, 'early');
      expect(store.games.skip(1).map((g) => g.id), [
        for (var i = 0; i < 40; i++) '$i',
      ]);
    });

    test('JSON round-trip preserves games and writes a version', () {
      store.record(makeGame(id: '1', time: 100));
      store.record(makeGame(id: '2', time: 200, completed: false));

      final json = store.toJson();
      expect(json['version'], StatsStore.schemaVersion);

      final restored = StatsStore.fromJson(json);
      expect(restored.all.totalGames, 2);
      expect(restored.all.completedGames, 1);
      expect(restored.all.averageSolveTime, 100.0);
      expect(restored.skippedRecords, 0);
    });

    test('reads files written before the version field', () {
      final restored = StatsStore.fromJson({
        'games': [makeGame(id: '1').toJson()],
      });
      expect(restored.games.single.id, '1');
    });

    test('one bad record keeps the rest', () {
      final good = makeGame(id: 'good').toJson();
      final restored = StatsStore.fromJson({
        'games': [
          {...good, 'id': 'future', 'difficulty': 'grandmaster'},
          'not a map',
          {...good, 'id': 'no-date', 'playedAt': 'yesterday'},
          good,
        ],
      });

      expect(restored.games.map((g) => g.id), ['good']);
      expect(restored.skippedRecords, 3);
    });

    test('missing games list reads as empty', () {
      expect(StatsStore.fromJson({}).games, isEmpty);
      expect(StatsStore.fromJson({'games': 'oops'}).games, isEmpty);
    });

    group('merge', () {
      test('adds unknown games by id and keeps known ones', () {
        store.record(makeGame(id: '1', time: 100, playedAt: DateTime(2026, 1)));
        store.record(makeGame(id: '3', time: 300, playedAt: DateTime(2026, 3)));

        final other = StatsStore()
          ..record(makeGame(id: '1', time: 999, playedAt: DateTime(2026, 1)))
          ..record(makeGame(id: '2', time: 200, playedAt: DateTime(2026, 2)));

        final added = store.merge(other);

        expect(added, 1);
        expect(store.games.map((g) => g.id), ['1', '2', '3']);
        // The existing record wins on an id clash.
        expect(store.games.first.solveTimeSeconds, 100);
      });

      test('merging the same data twice adds nothing', () {
        final other = StatsStore()..record(makeGame(id: 'x'));
        store.merge(other);
        expect(store.merge(other), 0);
        expect(store.games, hasLength(1));
      });
    });
  });
}
