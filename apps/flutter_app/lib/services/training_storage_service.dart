import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sudoku_core/sudoku_core.dart'
    show timestampFromJson, timestampToJson;

import 'json_file_store.dart';

/// A single leaderboard entry for a training game run.
class TrainingScore {
  final int streak;
  final int totalTimeMs;
  final DateTime playedAt;

  const TrainingScore({
    required this.streak,
    required this.totalTimeMs,
    required this.playedAt,
  });

  double get avgTimePerAnswer => streak > 0 ? totalTimeMs / (streak * 1000) : 0;

  Map<String, dynamic> toJson() => {
    'streak': streak,
    'totalTimeMs': totalTimeMs,
    'playedAt': timestampToJson(playedAt),
  };

  /// Reads a score, or returns null when it is malformed.
  static TrainingScore? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final streak = json['streak'];
    final totalTimeMs = json['totalTimeMs'];
    final playedAt = timestampFromJson(json['playedAt']);
    if (streak is! num || totalTimeMs is! num || playedAt == null) {
      return null;
    }
    return TrainingScore(
      streak: streak.toInt(),
      totalTimeMs: totalTimeMs.toInt(),
      playedAt: playedAt,
    );
  }

  /// Whether two scores record the same run (used to de-duplicate merges).
  bool sameRunAs(TrainingScore other) =>
      streak == other.streak &&
      totalTimeMs == other.totalTimeMs &&
      playedAt.isAtSameMomentAs(other.playedAt);

  /// Compare for ranking: higher streak wins, then shorter time.
  static int compare(TrainingScore a, TrainingScore b) {
    final streakCmp = b.streak.compareTo(a.streak);
    if (streakCmp != 0) return streakCmp;
    return a.totalTimeMs.compareTo(b.totalTimeMs);
  }

  /// Compare for ranking: lower streak (fewer guesses) wins, then shorter time.
  static int compareLowerBetter(TrainingScore a, TrainingScore b) {
    final streakCmp = a.streak.compareTo(b.streak);
    if (streakCmp != 0) return streakCmp;
    return a.totalTimeMs.compareTo(b.totalTimeMs);
  }
}

/// Difficulty modes for Number Rush.
enum NumberRushMode {
  chill('Chill', 10000, 7000, 200, [HouseType.box]),
  quick('Quick', 8000, 5000, 200, [HouseType.box]),
  sprint('Sprint', 5000, 2000, 100, HouseType.values);

  final String label;
  final int startingTimeMs;
  final int minTimeMs;
  final int decayPerRoundMs;
  final List<HouseType> houseTypes;

  const NumberRushMode(
    this.label,
    this.startingTimeMs,
    this.minTimeMs,
    this.decayPerRoundMs,
    this.houseTypes,
  );

  /// Time allowed for a given round (in ms).
  int timeForRound(int round) {
    final decayed = startingTimeMs - (round * decayPerRoundMs);
    return decayed < minTimeMs ? minTimeMs : decayed;
  }
}

/// Difficulty modes for Where Does N Go.
enum WhereDoesNGoMode {
  chill('Chill', 15000, 10000, 300, true),
  quick('Quick', 12000, 7000, 200, false),
  sprint('Sprint', 10000, 5000, 200, false);

  final String label;
  final int startingTimeMs;
  final int minTimeMs;
  final int decayPerRoundMs;

  /// Whether to highlight the target house on the board.
  final bool highlightHouse;

  const WhereDoesNGoMode(
    this.label,
    this.startingTimeMs,
    this.minTimeMs,
    this.decayPerRoundMs,
    this.highlightHouse,
  );

  /// Time allowed for a given round (in ms).
  int timeForRound(int round) {
    final decayed = startingTimeMs - (round * decayPerRoundMs);
    return decayed < minTimeMs ? minTimeMs : decayed;
  }
}

/// Difficulty modes for Candidate Fill.
enum CandidateFillMode {
  chill('Chill', 45000, 30000, 1000, [HouseType.box], 3, 4),
  quick('Quick', 35000, 20000, 800, HouseType.values, 4, 5),
  sprint('Sprint', 25000, 15000, 500, HouseType.values, 5, 6);

  final String label;
  final int startingTimeMs;
  final int minTimeMs;
  final int decayPerRoundMs;
  final List<HouseType> houseTypes;
  final int minEmptyCells;
  final int maxEmptyCells;

  const CandidateFillMode(
    this.label,
    this.startingTimeMs,
    this.minTimeMs,
    this.decayPerRoundMs,
    this.houseTypes,
    this.minEmptyCells,
    this.maxEmptyCells,
  );

  /// Time allowed for a given round (in ms).
  int timeForRound(int round) {
    final decayed = startingTimeMs - (round * decayPerRoundMs);
    return decayed < minTimeMs ? minTimeMs : decayed;
  }
}

/// Difficulty modes for Bulls & Cows.
enum BullsAndCowsMode {
  chill('Chill', 0, false, 10),
  quick('Quick', 30000, false, 10),
  sprint('Sprint', 20000, true, 12);

  final String label;

  /// Time per guess in ms (0 = no timer).
  final int timerMs;

  /// Whether repeated digits are allowed in the secret.
  final bool allowRepeats;

  /// Maximum number of guesses before game over.
  final int maxGuesses;

  const BullsAndCowsMode(
    this.label,
    this.timerMs,
    this.allowRepeats,
    this.maxGuesses,
  );

  bool get hasTimer => timerMs > 0;
}

/// Difficulty modes for Spot the Pattern.
enum SpotThePatternMode {
  chill('Chill', 20000, 15000, 300),
  quick('Quick', 17000, 12000, 200),
  sprint('Sprint', 15000, 10000, 200);

  final String label;
  final int startingTimeMs;
  final int minTimeMs;
  final int decayPerRoundMs;

  const SpotThePatternMode(
    this.label,
    this.startingTimeMs,
    this.minTimeMs,
    this.decayPerRoundMs,
  );

  /// Time allowed for a given round (in ms).
  int timeForRound(int round) {
    final decayed = startingTimeMs - (round * decayPerRoundMs);
    return decayed < minTimeMs ? minTimeMs : decayed;
  }
}

/// Difficulty modes for Candidate Killer.
enum CandidateKillerMode {
  chill('Chill', 25000, 18000, 500),
  quick('Quick', 20000, 13000, 400),
  sprint('Sprint', 18000, 10000, 300);

  final String label;
  final int startingTimeMs;
  final int minTimeMs;
  final int decayPerRoundMs;

  const CandidateKillerMode(
    this.label,
    this.startingTimeMs,
    this.minTimeMs,
    this.decayPerRoundMs,
  );

  /// Time allowed for a given round (in ms).
  int timeForRound(int round) {
    final decayed = startingTimeMs - (round * decayPerRoundMs);
    return decayed < minTimeMs ? minTimeMs : decayed;
  }
}

/// Type of house shown in Number Rush.
enum HouseType { box, row, column }

/// What was read from the training file: leaderboards plus the last played
/// key, and how many scores had to be skipped.
typedef _TrainingData = ({
  Map<String, List<TrainingScore>> leaderboards,
  String? lastPlayedKey,
  int skipped,
});

/// Persists training game leaderboards to a local JSON file.
class TrainingStorageService extends ChangeNotifier {
  static const fileName = 'sudoku_training.json';

  /// Version of the JSON layout written by [toJson]. 1 had no version
  /// field; 2 added it (as `_version`, since unprefixed keys are
  /// leaderboards).
  static const schemaVersion = 2;

  late final JsonFileStore _file;
  final Map<String, List<TrainingScore>> _leaderboards = {};
  String? _lastPlayedKey;

  /// The full game+mode key of the most recently played training game.
  String? get lastPlayedKey => _lastPlayedKey;

  static const _maxEntries = 10;

  /// Loads leaderboards from [directory] (the app documents directory by
  /// default).
  Future<void> init({Directory? directory}) async {
    _file = JsonFileStore(
      directory ?? await getApplicationDocumentsDirectory(),
      fileName,
    );
    final data = await _file.load(_parse, isPartial: (d) => d.skipped > 0);
    if (data == null) return;
    _leaderboards
      ..clear()
      ..addAll(data.leaderboards);
    _lastPlayedKey = data.lastPlayedKey;
  }

  /// The training file, if it could not be fully read at startup and was
  /// set aside.
  List<String> get quarantinedFiles => [?_file.quarantinedPath];

  /// Completes when every pending write has reached disk.
  Future<void> flush() => _file.flush();

  /// Get leaderboard for a game+mode key. Returns unmodifiable list.
  List<TrainingScore> getLeaderboard(String key) =>
      List.unmodifiable(_leaderboards[key] ?? []);

  /// Get best score (top of leaderboard) or null.
  TrainingScore? getBest(String key) {
    final board = _leaderboards[key];
    return (board != null && board.isNotEmpty) ? board.first : null;
  }

  /// Set the last played game+mode key (in memory only).
  /// Call [save] afterwards or rely on [addScore] to persist it.
  void setLastPlayedKey(String key) {
    _lastPlayedKey = key;
  }

  /// Persist current state to disk and notify listeners.
  Future<void> save() async {
    notifyListeners();
    await _file.write(toJson());
  }

  /// Add a score. Returns the 1-based rank if it made the board, or null.
  ///
  /// Ranks with [compareFn] when given, otherwise with the comparator the
  /// game's [key] calls for (fewer guesses win in Bulls & Cows, longer
  /// streaks everywhere else), so a caller cannot rank a board in the
  /// wrong direction by forgetting it.
  Future<int?> addScore(
    String key,
    TrainingScore score, {
    int Function(TrainingScore, TrainingScore)? compareFn,
  }) async {
    final cmp = compareFn ?? comparatorForKey(key);
    final board = _leaderboards.putIfAbsent(key, () => []);
    board.add(score);
    board.sort(cmp);
    if (board.length > _maxEntries) {
      board.removeRange(_maxEntries, board.length);
    }
    final rank = board.indexOf(score);
    await save();
    return rank == -1 ? null : rank + 1;
  }

  /// Storage key for Number Rush leaderboard.
  static String numberRushKey(NumberRushMode mode) => 'numberRush_${mode.name}';

  /// Storage key for Where Does N Go leaderboard.
  static String whereDoesNGoKey(WhereDoesNGoMode mode) =>
      'whereDoesNGo_${mode.name}';

  /// Storage key for Candidate Fill leaderboard.
  static String candidateFillKey(CandidateFillMode mode) =>
      'candidateFill_${mode.name}';

  /// Storage key for Bulls & Cows leaderboard.
  static String bullsAndCowsKey(BullsAndCowsMode mode) =>
      'bullsAndCows_${mode.name}';

  /// Storage key for Spot the Pattern leaderboard.
  static String spotThePatternKey(SpotThePatternMode mode) =>
      'spotThePattern_${mode.name}';

  /// Storage key for Candidate Killer leaderboard.
  static String candidateKillerKey(CandidateKillerMode mode) =>
      'candidateKiller_${mode.name}';

  /// Returns the ranking comparator for a leaderboard [key].
  static int Function(TrainingScore, TrainingScore) comparatorForKey(
    String key,
  ) {
    if (key.startsWith('bullsAndCows_')) {
      return TrainingScore.compareLowerBetter;
    }
    return TrainingScore.compare;
  }

  /// Number of scores across all leaderboards.
  int get totalScores =>
      _leaderboards.values.fold(0, (sum, board) => sum + board.length);

  /// Merges (or with [replace], substitutes) leaderboards from an export.
  /// Merged boards keep the best ten runs, without duplicates. Returns the
  /// number of scores read from [json].
  Future<int> importJson(
    Map<String, dynamic> json, {
    required bool replace,
  }) async {
    final data = _parse(json);
    if (replace) {
      _leaderboards
        ..clear()
        ..addAll(data.leaderboards);
      _lastPlayedKey = data.lastPlayedKey;
    } else {
      for (final MapEntry(:key, :value) in data.leaderboards.entries) {
        final board = _leaderboards.putIfAbsent(key, () => []);
        for (final score in value) {
          if (!board.any(score.sameRunAs)) board.add(score);
        }
        board.sort(comparatorForKey(key));
        if (board.length > _maxEntries) {
          board.removeRange(_maxEntries, board.length);
        }
      }
      _lastPlayedKey ??= data.lastPlayedKey;
    }
    await save();
    return data.leaderboards.values.fold<int>(0, (n, b) => n + b.length);
  }

  /// Reads the training file leniently: a malformed score or board is
  /// skipped (and counted) without losing the rest.
  static _TrainingData _parse(Map<String, dynamic> json) {
    var skipped = 0;
    final storedKey = json['_lastPlayedKey'];
    var lastKey = storedKey is String ? storedKey : null;
    if (lastKey == null) {
      // Migrate from old _lastPlayedMode format.
      final modeName = json['_lastPlayedMode'];
      for (final mode in NumberRushMode.values) {
        if (mode.name == modeName) lastKey = numberRushKey(mode);
      }
    }
    final leaderboards = <String, List<TrainingScore>>{};
    for (final entry in json.entries) {
      if (entry.key.startsWith('_')) continue; // Skip metadata keys.
      final raw = entry.value;
      if (raw is! List) {
        skipped++;
        continue;
      }
      final scores = <TrainingScore>[];
      for (final item in raw) {
        final score = TrainingScore.tryFromJson(item);
        if (score == null) {
          skipped++;
        } else {
          scores.add(score);
        }
      }
      scores.sort(comparatorForKey(entry.key));
      leaderboards[entry.key] = scores.take(_maxEntries).toList();
    }
    return (
      leaderboards: leaderboards,
      lastPlayedKey: lastKey,
      skipped: skipped,
    );
  }

  /// All leaderboards as JSON, as stored on disk and in exports.
  Map<String, dynamic> toJson() => {
    '_version': schemaVersion,
    '_lastPlayedKey': ?_lastPlayedKey,
    for (final entry in _leaderboards.entries)
      entry.key: entry.value.map((s) => s.toJson()).toList(),
  };
}
