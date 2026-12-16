import '../models/difficulty.dart';
import 'game_stats.dart';
import 'stats_slice.dart';

/// The player's game history. Aggregates live in [StatsSlice]: use [all]
/// for every game or [forDifficulty] for one level.
class StatsStore {
  StatsStore();

  /// Version of the JSON layout written by [toJson].
  ///
  /// 1 had no version field; 2 added it along with UTC timestamps and an
  /// explicit completion type on every game.
  static const schemaVersion = 2;

  final List<GameStats> _games = [];

  /// Records that could not be read by [StatsStore.fromJson] and were
  /// skipped.
  int skippedRecords = 0;

  /// All recorded game stats, oldest first (by [GameStats.playedAt]).
  ///
  /// Streaks read this order, so it is kept sorted even after an import
  /// merges in games from another device.
  List<GameStats> get games => List.unmodifiable(_games);

  /// Aggregates over every game.
  StatsSlice get all => StatsSlice(_games);

  /// Aggregates over the games of one difficulty.
  StatsSlice forDifficulty(Difficulty d) => StatsSlice(gamesForDifficulty(d));

  /// Records a finished game.
  void record(GameStats stats) {
    _games.add(stats);
    // Games are recorded as they finish, so this is almost always already
    // in order; only a clock change can put a game out of place.
    if (_games.length > 1 &&
        stats.playedAt.isBefore(_games[_games.length - 2].playedAt)) {
      _sort();
    }
  }

  /// Games filtered to a single difficulty, oldest first.
  List<GameStats> gamesForDifficulty(Difficulty d) =>
      _games.where((g) => g.difficulty == d).toList();

  /// Top completed games sorted by fastest solve time.
  ///
  /// Optionally filter by [difficulty] and/or [assistLevel].
  List<GameStats> topScores({
    Difficulty? difficulty,
    String? assistLevel,
    int limit = 10,
  }) {
    var results = _games.where((g) => g.completed);
    if (difficulty != null) {
      results = results.where((g) => g.difficulty == difficulty);
    }
    if (assistLevel != null) {
      results = results.where((g) => g.assistLevel == assistLevel);
    }
    final sorted = results.toList()
      ..sort((a, b) => a.solveTimeSeconds.compareTo(b.solveTimeSeconds));
    return sorted.take(limit).toList();
  }

  /// Adds the games in [other] whose [GameStats.id] is not already recorded.
  /// Returns the number of games added.
  int merge(StatsStore other) {
    final known = {for (final g in _games) g.id};
    var added = 0;
    for (final g in other._games) {
      if (known.add(g.id)) {
        _games.add(g);
        added++;
      }
    }
    if (added > 0) _sort();
    return added;
  }

  /// Sorts by [GameStats.playedAt], keeping the recorded order for equal
  /// times (`List.sort` is not stable, and streaks depend on order).
  void _sort() {
    final indexed = _games.indexed.toList()
      ..sort((a, b) {
        final byTime = a.$2.playedAt.compareTo(b.$2.playedAt);
        return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
      });
    _games
      ..clear()
      ..addAll(indexed.map((e) => e.$2));
  }

  Map<String, dynamic> toJson() => {
    'version': schemaVersion,
    'games': _games.map((g) => g.toJson()).toList(),
  };

  /// Reads a store, skipping (and counting in [skippedRecords]) games that
  /// cannot be read rather than failing the whole file.
  factory StatsStore.fromJson(Map<String, dynamic> json) {
    final store = StatsStore();
    final games = json['games'];
    if (games is! List) return store;
    for (final g in games) {
      try {
        store._games.add(GameStats.fromJson(g as Map<String, dynamic>));
      } catch (_) {
        // One unreadable game (wrong type, unknown difficulty) must not lose
        // the whole history.
        store.skippedRecords++;
      }
    }
    store._sort();
    return store;
  }
}
