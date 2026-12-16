import '../models/board.dart';
import '../models/candidate_set.dart';
import '../models/difficulty.dart';
import 'candidate_helper.dart';
import 'solve_result.dart';
import 'solve_step.dart';
import 'strategy.dart';
import 'strategy_type.dart';
import 'strategies/strategies.dart';

/// Step-by-step Sudoku solver that applies strategies in order of difficulty.
///
/// The solver iterates through strategies from easiest to hardest, applying
/// the simplest applicable strategy at each step. It returns the full solve
/// path and classifies the puzzle's difficulty from a human perspective.
class Solver {
  /// Strategies in ascending [StrategyType.weight] order, so the solver
  /// always takes the easiest step a human could find.
  ///
  /// Each entry's `type` is the lightest strategy the object can report
  /// (e.g. [UniqueRectangle] reports types 1-4 and sits at type 1's weight).
  /// Because weights never decrease across tiers, every strategy of a tier
  /// runs before any strategy of a harder tier.
  ///
  /// Forcing Chain is trial-like ("assume each candidate, see what follows"),
  /// so it is the heaviest strategy and runs last, after ALS and Sue de Coq.
  static final List<({StrategyType type, Strategy strategy})> _strategies = [
    // Beginner
    (type: StrategyType.hiddenSingle, strategy: HiddenSingle()),
    (type: StrategyType.nakedSingle, strategy: NakedSingle()),
    // Easy
    (type: StrategyType.pointingPair, strategy: Pointing()),
    (type: StrategyType.boxLineReduction, strategy: BoxLineReduction()),
    (type: StrategyType.nakedPair, strategy: NakedSubset(2)),
    (type: StrategyType.hiddenPair, strategy: HiddenSubset(2)),
    // Medium
    (type: StrategyType.nakedTriple, strategy: NakedSubset(3)),
    (type: StrategyType.hiddenTriple, strategy: HiddenSubset(3)),
    (type: StrategyType.nakedQuad, strategy: NakedSubset(4)),
    (type: StrategyType.hiddenQuad, strategy: HiddenSubset(4)),
    (type: StrategyType.xWing, strategy: Fish(2)),
    (type: StrategyType.swordfish, strategy: Fish(3)),
    // Hard
    (type: StrategyType.jellyfish, strategy: Fish(4)),
    (type: StrategyType.uniqueRectangleType1, strategy: UniqueRectangle()),
    (type: StrategyType.xyWing, strategy: XYWing()),
    (type: StrategyType.xyzWing, strategy: XYZWing()),
    // Expert
    (type: StrategyType.simpleColoring, strategy: SimpleColoring()),
    (type: StrategyType.xChain, strategy: XChain()),
    (type: StrategyType.xyChain, strategy: XYChain()),
    (type: StrategyType.alternatingInferenceChain, strategy: AIC()),
    // Master
    (type: StrategyType.almostLockedSet, strategy: AlmostLockedSet()),
    (type: StrategyType.sueDeCoq, strategy: SueDeCoq()),
    (type: StrategyType.forcingChain, strategy: ForcingChain()),
  ];

  /// The order in which the solver tries strategies (one entry per strategy
  /// object, see [_strategies]).
  static List<StrategyType> get strategyOrder =>
      List.unmodifiable(_strategies.map((e) => e.type));

  static final Backtracking _backtracking = Backtracking();

  /// Solves the puzzle step-by-step, returning the full solve path.
  ///
  /// The board is cloned internally - the original is not modified.
  /// If [useBacktracking] is true (default), backtracking is used as a
  /// last resort when no logical strategy applies.
  SolveResult solve(Board board, {bool useBacktracking = true}) {
    final work = board.clone();

    // An invalid starting board can never be solved.
    if (!work.isValid) {
      return const SolveResult(
        steps: [],
        difficulty: Difficulty.beginner,
        isSolved: false,
      );
    }

    // Count givens before solving.
    var givenCount = 0;
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        if (work.getCell(r, c).isFilled) givenCount++;
      }
    }

    computeCandidates(work);

    final steps = <SolveStep>[];

    while (!work.isSolved) {
      final step = _findNextStep(work);

      if (step != null) {
        steps.add(step);
        applyStep(work, step);
        continue;
      }

      // No logical strategy found - try backtracking as fallback.
      if (useBacktracking) {
        final btStep = _backtracking.apply(work);
        if (btStep != null) {
          steps.add(btStep);
          applyStep(work, btStep);
          continue;
        }
      }

      // Stuck - puzzle cannot be solved.
      break;
    }

    final difficulty = classifyPuzzle(steps: steps, givenCount: givenCount);

    return SolveResult(
      steps: steps,
      difficulty: difficulty,
      isSolved: work.isSolved,
    );
  }

  /// Returns the next logical step for the current board state, or `null`
  /// if no strategy applies.
  ///
  /// This is the entry point for the hint system - it finds what the player
  /// should do next without solving the entire puzzle.
  ///
  /// Candidates must already be computed on [board].
  SolveStep? nextStep(Board board) => _findNextStep(board);

  /// Tries each strategy in order and returns the first applicable step.
  SolveStep? _findNextStep(Board board) {
    for (final entry in _strategies) {
      final step = entry.strategy.apply(board);
      if (step != null) return step;
    }
    return null;
  }

  /// Applies a solve step to the board: places values and eliminates candidates.
  void applyStep(Board board, SolveStep step) {
    for (final placement in step.placements) {
      final cell = board.getCell(placement.row, placement.col);
      cell.setValue(placement.value);
      cell.setCandidates(CandidateSet());
      // Remove this value from all peers' candidates.
      for (final peer in board.peers(placement.row, placement.col)) {
        peer.removeCandidate(placement.value);
      }
    }

    for (final elimination in step.eliminations) {
      final cell = board.getCell(elimination.row, elimination.col);
      cell.removeCandidate(elimination.value);
    }
  }

  // ---------------------------------------------------------------------------
  // Human-calibrated difficulty classification
  // ---------------------------------------------------------------------------

  /// Classifies a puzzle's difficulty from a human perspective.
  ///
  /// Takes into account:
  /// - **Hardest strategy required** (primary factor)
  /// - **Number of givens** (fewer = harder to scan)
  /// - **Total solve steps** (more steps = more mental work)
  /// - **Frequency of advanced strategies** (using X-Wing once vs five times)
  static Difficulty classifyPuzzle({
    required List<SolveStep> steps,
    required int givenCount,
  }) {
    if (steps.isEmpty) return Difficulty.beginner;

    // 1. Find the hardest strategy weight.
    var maxWeight = 0;
    for (final step in steps) {
      final w = step.strategy.weight;
      if (w > maxWeight) maxWeight = w;
    }

    // 2. Compute a weighted score from all steps.
    //    Sum of weights for non-single strategies (they add cognitive load).
    var advancedScore = 0;
    for (final step in steps) {
      final w = step.strategy.weight;
      if (w > 2) advancedScore += w;
    }

    // 3. Adjust for given count - fewer givens means harder scanning.
    //    Baseline: 36 givens is "neutral". Each given below adds difficulty.
    final givenPenalty = (36 - givenCount).clamp(0, 20);

    // 4. Step count penalty - more steps = more work.
    final stepPenalty = (steps.length - 30).clamp(0, 20);

    // 5. Combine into a final score.
    //    maxWeight is the dominant factor; others are modifiers.
    final score =
        maxWeight * 3 + advancedScore ~/ 4 + givenPenalty + stepPenalty;

    // 6. Map score to difficulty.
    if (score <= 12) return Difficulty.beginner;
    if (score <= 30) return Difficulty.easy;
    if (score <= 55) return Difficulty.medium;
    if (score <= 85) return Difficulty.hard;
    if (score <= 130) return Difficulty.expert;
    return Difficulty.master;
  }

  /// Maps a single strategy type to a difficulty level.
  ///
  /// This is a simplified classification - [classifyPuzzle] gives a more
  /// accurate human-calibrated result by considering the full solve context.
  static Difficulty classifyDifficulty(StrategyType strategy) {
    final weight = strategy.weight;
    // Use thresholds that align with the weight ranges.
    if (weight <= 2) return Difficulty.beginner;
    if (weight <= 6) return Difficulty.easy;
    if (weight <= 20) return Difficulty.medium;
    if (weight <= 30) return Difficulty.hard;
    if (weight <= 50) return Difficulty.expert;
    return Difficulty.master;
  }
}
