import '../solver/solve_step.dart';
import '../solver/strategy_type.dart';
import '../models/difficulty.dart';

/// Complete analysis of a solved puzzle.
class PuzzleAnalysis {
  /// Ordered list of all logical steps taken to solve the puzzle.
  final List<SolveStep> steps;

  /// How many times each strategy was used, ordered by first appearance.
  final List<StrategyCount> strategyCounts;

  /// The most advanced strategy used (defines the puzzle's difficulty).
  final StrategyType hardestStrategy;

  /// Difficulty classification.
  final Difficulty difficulty;

  /// Breakdown of how the difficulty score was computed.
  final DifficultyScoreBreakdown scoreBreakdown;

  /// Solve order for each cell: 81 entries (row-major), 0 = given, 1..N = order.
  final List<int> solveOrder;

  /// Cells that required the most advanced techniques.
  final List<BottleneckCell> bottlenecks;

  const PuzzleAnalysis({
    required this.steps,
    required this.strategyCounts,
    required this.hardestStrategy,
    required this.difficulty,
    required this.scoreBreakdown,
    required this.solveOrder,
    required this.bottlenecks,
  });
}

/// A strategy and its usage count, preserving first-appearance order.
class StrategyCount {
  final StrategyType strategy;
  final int count;

  const StrategyCount(this.strategy, this.count);
}

/// The score range of each level, inclusive. A puzzle's score always lands
/// in its level's band: the level (from the hardest strategy's tier) sets the
/// floor, and the workload moves it up inside the band.
const Map<Difficulty, ({int min, int max})> difficultyScoreBands = {
  Difficulty.beginner: (min: 0, max: 12),
  Difficulty.easy: (min: 13, max: 30),
  Difficulty.medium: (min: 31, max: 55),
  Difficulty.hard: (min: 56, max: 85),
  Difficulty.expert: (min: 86, max: 130),
  Difficulty.master: (min: 131, max: 200),
};

/// Breakdown of difficulty score components.
///
/// The level is decided by the hardest strategy's tier alone; the score
/// ranks puzzles within a level:
/// `totalScore = hardestContribution + min(advancedContribution +
/// givenPenalty + stepPenalty, band width)`.
class DifficultyScoreBreakdown {
  /// Weight of the hardest strategy used (see [StrategyType.weight]).
  final int hardestWeight;

  /// The floor of the puzzle's level in [difficultyScoreBands], set by the
  /// tier of the hardest strategy used.
  final int hardestContribution;

  /// Sum of weights of every non-single step.
  final int advancedTotal;

  /// advancedTotal ~/ 4.
  final int advancedContribution;

  /// Number of given (pre-filled) cells.
  final int givenCount;

  /// max(0, 36 - givenCount), clamped to 20.
  final int givenPenalty;

  /// Total number of solve steps.
  final int stepCount;

  /// max(0, stepCount - 30), clamped to 20.
  final int stepPenalty;

  /// Final score: the level floor plus the workload, capped at the top of
  /// the level's band so the score never contradicts the level.
  final int totalScore;

  /// The level floor plus the whole workload, before the band cap.
  int get uncappedScore =>
      hardestContribution + advancedContribution + givenPenalty + stepPenalty;

  /// Points dropped to keep the score inside its level's band: a long or
  /// sparse puzzle at a low level reaches the top of its band early. Zero
  /// when nothing was capped. Shown so the breakdown adds up to the total.
  int get levelCap => uncappedScore - totalScore;

  const DifficultyScoreBreakdown({
    required this.hardestWeight,
    required this.hardestContribution,
    required this.advancedTotal,
    required this.advancedContribution,
    required this.givenCount,
    required this.givenPenalty,
    required this.stepCount,
    required this.stepPenalty,
    required this.totalScore,
  });
}

/// A cell that required an advanced technique to solve - either placed by
/// one directly, or the first placement an advanced elimination unlocked.
class BottleneckCell {
  final int row;
  final int col;
  final int value;
  final StrategyType strategy;

  /// Index into the steps list (for scroll-to in UI) of the step credited
  /// with [strategy] - the advanced step, not the single that followed it.
  final int stepIndex;

  const BottleneckCell({
    required this.row,
    required this.col,
    required this.value,
    required this.strategy,
    required this.stepIndex,
  });
}

/// How a puzzle was completed.
enum CompletionType {
  /// Player solved it themselves.
  solved,

  /// Player triggered analysis (solution was revealed).
  analyzed,

  /// Player abandoned the puzzle.
  abandoned,
}
