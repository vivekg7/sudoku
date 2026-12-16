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
/// path and grades the puzzle by the tier of the hardest strategy it needed.
class Solver {
  /// Strategies in ascending [StrategyType.weight] order, so the solver
  /// always takes the easiest step a human could find.
  ///
  /// Each entry's `type` is the lightest strategy the object can report
  /// (e.g. [UniqueRectangle] reports types 1-4 and sits at type 1's weight).
  /// Because weights never decrease across tiers, every strategy of a tier
  /// runs before any strategy of a harder tier - [solve]'s `maxTier` relies
  /// on that.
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
  ///
  /// If [maxTier] is given, only strategies up to that tier are tried; a
  /// puzzle that needs anything harder comes back unsolved (unless
  /// backtracking finishes it). Strategies run in the same order either
  /// way, so when a capped solve succeeds its steps are identical to an
  /// uncapped one - it just gives up sooner on puzzles that are too hard.
  SolveResult solve(
    Board board, {
    bool useBacktracking = true,
    Difficulty? maxTier,
  }) {
    final work = board.clone();

    // An invalid starting board can never be solved.
    if (!work.isValid) {
      return const SolveResult(
        steps: [],
        difficulty: Difficulty.beginner,
        isSolved: false,
      );
    }

    computeCandidates(work);

    final steps = <SolveStep>[];

    while (!work.isSolved) {
      final step = _findNextStep(work, maxTier: maxTier);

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

    return SolveResult(
      steps: steps,
      difficulty: classifyPuzzle(steps: steps),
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
  SolveStep? _findNextStep(Board board, {Difficulty? maxTier}) {
    for (final entry in _strategies) {
      if (maxTier != null && entry.type.tier.index > maxTier.index) break;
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
  // Difficulty classification
  // ---------------------------------------------------------------------------

  /// Grades a solve path: the puzzle's level is the [StrategyType.tier] of
  /// the hardest strategy it needed, exactly as the in-app Difficulty
  /// Reference describes each level.
  ///
  /// Givens and step count deliberately don't move a puzzle between levels -
  /// a 24-given puzzle that only needs singles is still Beginner logic, just
  /// more of it. They only rank puzzles within a level (see the analysis
  /// score). Beginner and Easy are told apart by strategy alone: the
  /// reference defines Beginner as singles only and Easy as the level that
  /// introduces intersections and pairs.
  ///
  /// Mistake-correction steps ([StrategyType.wrongValue]) never raise the
  /// level; a backtracking step grades as Master.
  static Difficulty classifyPuzzle({required List<SolveStep> steps}) {
    var level = Difficulty.beginner;
    for (final step in steps) {
      if (step.strategy.tier.index > level.index) level = step.strategy.tier;
    }
    return level;
  }

  /// The difficulty tier of a single strategy - see [StrategyType.tier].
  static Difficulty classifyDifficulty(StrategyType strategy) => strategy.tier;
}
