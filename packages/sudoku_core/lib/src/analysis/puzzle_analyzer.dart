import '../models/board.dart';
import '../models/difficulty.dart';
import '../models/puzzle.dart';
import '../solver/solve_step.dart';
import '../solver/solver_engine.dart';
import '../solver/strategy_type.dart';
import 'puzzle_analysis.dart';

/// Generates a [PuzzleAnalysis] from a puzzle's cached solve result.
///
/// This is a pure transformation - no new solving is performed.
class PuzzleAnalyzer {
  /// Generate a full analysis from a puzzle.
  ///
  /// The puzzle must have a non-null [Puzzle.solveResult].
  /// If [wrongCells] is provided, a correction step is prepended to the
  /// analysis showing which wrong values need to be removed first.
  static PuzzleAnalysis analyze(
    Puzzle puzzle, {
    List<Removal> wrongCells = const [],
  }) {
    final solveResult = puzzle.solveResult;
    if (solveResult == null) {
      throw ArgumentError('Puzzle has no cached solveResult');
    }

    final steps = <SolveStep>[
      if (wrongCells.isNotEmpty)
        SolveStep(
          strategy: StrategyType.wrongValue,
          removals: wrongCells,
          involvedCells: [for (final w in wrongCells) (row: w.row, col: w.col)],
          description: wrongCells.length == 1
              ? 'Remove wrong value ${wrongCells.first.value} '
                    'from R${wrongCells.first.row + 1}C${wrongCells.first.col + 1}'
              : 'Remove ${wrongCells.length} wrong values: '
                    '${wrongCells.map((w) => '${w.value} from R${w.row + 1}C${w.col + 1}').join(', ')}',
        ),
      ...solveResult.steps,
    ];

    // Strategy counts ordered by first appearance.
    final strategyCounts = _buildStrategyCounts(steps);

    // Hardest strategy by weight.
    final hardestStrategy = StrategyType.hardestOf(
      steps.map((s) => s.strategy),
    )!;

    // Given count.
    final givenCount = _countGivens(puzzle.initialBoard);

    // Difficulty score breakdown.
    final scoreBreakdown = _buildScoreBreakdown(
      steps,
      givenCount,
      solveResult.difficulty,
    );

    // Solve order: 81 entries, 0 = given, 1..N = order solved.
    final solveOrder = _buildSolveOrder(puzzle.initialBoard, steps);

    // Bottleneck cells: placements that required the hardest techniques.
    final bottlenecks = _findBottlenecks(steps, hardestStrategy);

    return PuzzleAnalysis(
      steps: steps,
      strategyCounts: strategyCounts,
      hardestStrategy: hardestStrategy,
      difficulty: solveResult.difficulty,
      scoreBreakdown: scoreBreakdown,
      solveOrder: solveOrder,
      bottlenecks: bottlenecks,
    );
  }

  static List<StrategyCount> _buildStrategyCounts(List<SolveStep> steps) {
    final order = <StrategyType>[];
    final counts = <StrategyType, int>{};
    for (final step in steps) {
      if (!counts.containsKey(step.strategy)) {
        order.add(step.strategy);
      }
      counts[step.strategy] = (counts[step.strategy] ?? 0) + 1;
    }
    return [
      for (final strategy in order) StrategyCount(strategy, counts[strategy]!),
    ];
  }

  static int _countGivens(Board board) {
    var count = 0;
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        if (board.getCell(r, c).isGiven) count++;
      }
    }
    return count;
  }

  /// The level comes from the hardest strategy's tier (see
  /// [Solver.classifyPuzzle]); the score places the puzzle inside that
  /// level's band of [difficultyScoreBands] by how much work it is - how
  /// many advanced steps, how few givens, how long the solve.
  static DifficultyScoreBreakdown _buildScoreBreakdown(
    List<SolveStep> steps,
    int givenCount,
    Difficulty level,
  ) {
    var maxWeight = 0;
    var advancedTotal = 0;
    for (final step in steps) {
      final w = step.strategy.weight;
      if (w > maxWeight) maxWeight = w;
      if (step.strategy.tier != Difficulty.beginner) advancedTotal += w;
    }

    final band = difficultyScoreBands[level]!;
    final advancedContribution = advancedTotal ~/ 4;
    final givenPenalty = (36 - givenCount).clamp(0, 20);
    final stepPenalty = (steps.length - 30).clamp(0, 20);
    final workload = advancedContribution + givenPenalty + stepPenalty;
    final totalScore = band.min + workload.clamp(0, band.max - band.min);

    return DifficultyScoreBreakdown(
      hardestWeight: maxWeight,
      hardestContribution: band.min,
      advancedTotal: advancedTotal,
      advancedContribution: advancedContribution,
      givenCount: givenCount,
      givenPenalty: givenPenalty,
      stepCount: steps.length,
      stepPenalty: stepPenalty,
      totalScore: totalScore,
    );
  }

  static List<int> _buildSolveOrder(Board initialBoard, List<SolveStep> steps) {
    final order = List.filled(81, 0);

    // Mark givens as 0 (they're already 0, but be explicit).
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        if (initialBoard.getCell(r, c).isGiven) {
          order[r * 9 + c] = 0;
        }
      }
    }

    // Assign solve order based on placement sequence.
    var seq = 1;
    for (final step in steps) {
      for (final p in step.placements) {
        order[p.row * 9 + p.col] = seq++;
      }
    }

    return order;
  }

  /// Cells whose placement needed the hardest techniques of the solve.
  ///
  /// Advanced strategies almost never place a value themselves - they
  /// eliminate candidates, and a single then finishes the job. Because the
  /// solver always takes the easiest step available, no single existed when
  /// it reached for an elimination, so the first placement after a run of
  /// elimination-only steps is the one that run unlocked. That placement is
  /// credited to the hardest step in the run (its strategy and step index),
  /// unless the placing step is itself at least as hard.
  ///
  /// A step is hard enough if it is beyond singles and within roughly one
  /// tier of the hardest strategy used (weight >= 70% of its weight).
  /// Singles-only puzzles therefore have no bottlenecks.
  static List<BottleneckCell> _findBottlenecks(
    List<SolveStep> steps,
    StrategyType hardestStrategy,
  ) {
    final threshold = (hardestStrategy.weight * 0.7).ceil();
    bool isHardEnough(StrategyType s) =>
        s.tier != Difficulty.beginner && s.weight >= threshold;

    final bottlenecks = <BottleneckCell>[];
    int? unlockedBy; // hardest qualifying elimination since last placement
    for (var i = 0; i < steps.length; i++) {
      final step = steps[i];
      if (step.placements.isEmpty) {
        if (isHardEnough(step.strategy) &&
            (unlockedBy == null ||
                step.strategy.weight > steps[unlockedBy].strategy.weight)) {
          unlockedBy = i;
        }
        continue;
      }

      var credit = isHardEnough(step.strategy) ? i : null;
      if (unlockedBy != null &&
          (credit == null ||
              steps[unlockedBy].strategy.weight > step.strategy.weight)) {
        credit = unlockedBy;
      }
      unlockedBy = null;
      if (credit == null) continue;

      for (final p in step.placements) {
        bottlenecks.add(
          BottleneckCell(
            row: p.row,
            col: p.col,
            value: p.value,
            strategy: steps[credit].strategy,
            stepIndex: credit,
          ),
        );
      }
    }
    return bottlenecks;
  }
}
