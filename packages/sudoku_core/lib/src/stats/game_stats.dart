import '../analysis/puzzle_analysis.dart';
import '../hint/hint.dart';
import '../models/difficulty.dart';
import '../solver/strategy_type.dart';
import 'json_helpers.dart';

/// Stats recorded for a single finished game: solved, analyzed (solution
/// revealed) or abandoned (in-progress save deleted).
class GameStats {
  /// Unique identifier for the game.
  final String id;

  /// Puzzle difficulty.
  final Difficulty difficulty;

  /// Total solve time in seconds.
  final int solveTimeSeconds;

  /// Whether the player solved the puzzle themselves.
  ///
  /// Kept alongside [completionType] for older readers of exported files;
  /// it is true exactly when [completionType] is [CompletionType.solved].
  final bool completed;

  /// Hints taken, broken down by layer.
  final Map<HintLevel, int> hintsByLevel;

  /// Hints taken, broken down by strategy type.
  final Map<StrategyType, int> hintsByStrategy;

  /// When the game was played.
  final DateTime playedAt;

  /// The puzzle's initial board as an 81-char flat string (for identification).
  final String puzzleId;

  // -- Settings context (what was active during the game) --

  /// Assistance level name (e.g. 'none', 'basic', 'standard', 'full').
  final String assistLevel;

  /// Whether pencil notes were enabled.
  final bool notesEnabled;

  /// Whether the timer was visible.
  final bool showTimer;

  /// Board layout name (e.g. 'circular', 'classic').
  final String boardLayout;

  /// Number of conflicting placements made during the game.
  final int mistakeCount;

  /// Individual assist toggle states active during the game.
  final Map<String, dynamic> assistToggles;

  /// How the game ended.
  ///
  /// Records written before this was tracked for every game have no value;
  /// they are read as [CompletionType.solved] when [completed] and
  /// [CompletionType.abandoned] otherwise (the only unsolved games recorded
  /// without a type were CLI sessions quit before solving).
  final CompletionType completionType;

  const GameStats({
    required this.id,
    required this.difficulty,
    required this.solveTimeSeconds,
    required this.completed,
    this.hintsByLevel = const {},
    this.hintsByStrategy = const {},
    required this.playedAt,
    this.puzzleId = '',
    this.assistLevel = 'full',
    this.notesEnabled = true,
    this.showTimer = true,
    this.boardLayout = 'circular',
    this.mistakeCount = 0,
    this.assistToggles = const {},
    CompletionType? completionType,
  }) : assert(
         completionType == null ||
             (completionType == CompletionType.solved) == completed,
         'completed must be true exactly for solved games',
       ),
       completionType =
           completionType ??
           (completed ? CompletionType.solved : CompletionType.abandoned);

  /// Total number of hints taken across all layers.
  int get totalHints =>
      hintsByLevel.values.fold(0, (sum, count) => sum + count);

  /// Whether any hints were used.
  bool get usedHints => totalHints > 0;

  Map<String, dynamic> toJson() => {
    'id': id,
    'difficulty': difficulty.name,
    'solveTimeSeconds': solveTimeSeconds,
    'completed': completed,
    'hintsByLevel': enumCountMapToJson(hintsByLevel),
    'hintsByStrategy': enumCountMapToJson(hintsByStrategy),
    'playedAt': timestampToJson(playedAt),
    'puzzleId': puzzleId,
    'assistLevel': assistLevel,
    'notesEnabled': notesEnabled,
    'showTimer': showTimer,
    'boardLayout': boardLayout,
    'mistakeCount': mistakeCount,
    'assistToggles': assistToggles,
    'completionType': completionType.name,
  };

  /// Reads a record, tolerating unknown hint levels and strategies (they
  /// are dropped) and missing optional fields (defaults).
  ///
  /// Throws [RecordFormatException] when the record cannot be used at all:
  /// no id, an unknown difficulty, or no valid time or date.
  factory GameStats.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final difficulty = enumByNameOrNull(Difficulty.values, json['difficulty']);
    final solveTime = intOrNull(json['solveTimeSeconds']);
    final playedAt = timestampFromJson(json['playedAt']);
    if (id is! String || difficulty == null) {
      throw RecordFormatException('Unreadable game: id=$id');
    }
    if (solveTime == null || playedAt == null) {
      throw RecordFormatException('Game $id has no valid time or date');
    }
    final completionType = enumByNameOrNull(
      CompletionType.values,
      json['completionType'],
    );
    final completed =
        json['completed'] as bool? ?? completionType == CompletionType.solved;
    final toggles = json['assistToggles'];
    return GameStats(
      id: id,
      difficulty: difficulty,
      solveTimeSeconds: solveTime,
      // A stored type wins over the legacy flag, so the two can never
      // disagree after a load.
      completed: completionType == null
          ? completed
          : completionType == CompletionType.solved,
      hintsByLevel: enumCountMap(HintLevel.values, json['hintsByLevel']),
      hintsByStrategy: enumCountMap(
        StrategyType.values,
        json['hintsByStrategy'],
      ),
      playedAt: playedAt,
      puzzleId: json['puzzleId'] as String? ?? '',
      assistLevel: json['assistLevel'] as String? ?? 'full',
      notesEnabled: json['notesEnabled'] as bool? ?? true,
      showTimer: json['showTimer'] as bool? ?? true,
      boardLayout: json['boardLayout'] as String? ?? 'circular',
      mistakeCount: intOrNull(json['mistakeCount']) ?? 0,
      assistToggles: toggles is Map<String, dynamic> ? toggles : const {},
      completionType: completionType,
    );
  }
}
