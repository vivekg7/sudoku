import 'dart:math';

import '../models/board.dart';
import '../models/difficulty.dart';
import '../models/puzzle.dart';
import '../quotes/quote_repository.dart';
import '../solver/solver_engine.dart';
import '../solver/strategy_type.dart';
import 'practice_puzzles.dart';
import 'puzzle_generator.dart';

/// The outcome of one [PracticeGenerator.search] call.
typedef PracticeSearch = ({Puzzle? puzzle, int tried});

/// Finds puzzles for practising one strategy: puzzles at the strategy's
/// level whose solve path uses it.
///
/// The solver always takes the easiest step available, so a strategy in the
/// solve path means the puzzle reached a point where nothing easier worked
/// and that strategy did: the player has to find it (or something at least
/// as hard) to get through. The puzzle is graded at the strategy's own
/// level, so nothing from a harder level is needed.
///
/// Most strategies turn up in a few percent of puzzles or more at their
/// level, so [search] generates until one does. A few almost never do (see
/// [bundledStrategies]); those come from puzzles found ahead of time by
/// `tool/find_practice_puzzles.dart`.
class PracticeGenerator {
  PracticeGenerator({Random? random})
    : _random = random ?? Random(),
      _generator = PuzzleGenerator(
        random: random,
        minGivens: const {Difficulty.beginner: beginnerMinGivens},
      );

  final Random _random;
  final PuzzleGenerator _generator;

  /// The fewest givens of a Beginner practice puzzle. Normal Beginner
  /// puzzles keep 40, and with that many a hidden single is always there
  /// first, so a naked single is never needed. 28 makes one needed in about
  /// a third of puzzles.
  static const beginnerMinGivens = 28;

  /// Strategies practised with bundled puzzles. Fewer than one generated
  /// puzzle in several hundred (Naked Quad, Jellyfish) or thousands (Hidden
  /// Quad) needs them: the solver nearly always finds an easier move first.
  static const Set<StrategyType> bundledStrategies = {
    StrategyType.nakedQuad,
    StrategyType.hiddenQuad,
    StrategyType.jellyfish,
  };

  /// Whether [strategy] can be practised: any logical strategy, as long as
  /// a bundled one has puzzles.
  static bool canPractice(StrategyType strategy) =>
      strategy.isLogical &&
      (!bundledStrategies.contains(strategy) ||
          (bundledPracticePuzzles[strategy]?.isNotEmpty ?? false));

  /// Looks for a puzzle that needs [strategy] for about [budget], then
  /// returns it, or `null` with how many puzzles were tried so the caller
  /// can show progress and call again.
  ///
  /// A bundled strategy returns at once with one of its bundled puzzles,
  /// chosen at random, preferring any whose board is not in [exclude]
  /// (recently played ones).
  PracticeSearch search(
    StrategyType strategy, {
    Duration budget = const Duration(milliseconds: 800),
    Set<String> exclude = const {},
  }) {
    if (!canPractice(strategy)) {
      throw ArgumentError.value(strategy, 'strategy', 'cannot be practised');
    }
    if (bundledStrategies.contains(strategy)) {
      return (puzzle: _bundled(strategy, exclude), tried: 1);
    }

    final watch = Stopwatch()..start();
    var tried = 0;
    do {
      final puzzle = _generator.generate(strategy.tier);
      tried++;
      if (puzzle != null && uses(puzzle, strategy)) {
        return (puzzle: _forPractice(puzzle, strategy), tried: tried);
      }
    } while (watch.elapsed < budget);
    return (puzzle: null, tried: tried);
  }

  /// [puzzle], marked as practice for [strategy].
  static Puzzle _forPractice(Puzzle puzzle, StrategyType strategy) => Puzzle(
    initialBoard: puzzle.initialBoard,
    solution: puzzle.solution,
    board: puzzle.board,
    difficulty: puzzle.difficulty,
    solveResult: puzzle.solveResult,
    quoteId: puzzle.quoteId,
    practiceStrategy: strategy,
  );

  /// Whether [puzzle]'s solve path uses [strategy].
  static bool uses(Puzzle puzzle, StrategyType strategy) =>
      puzzle.solveResult?.steps.any((s) => s.strategy == strategy) ?? false;

  Puzzle? _bundled(StrategyType strategy, Set<String> exclude) {
    final all = bundledPracticePuzzles[strategy]!;
    final fresh = [
      for (final p in all)
        if (!exclude.contains(p)) p,
    ];
    final pool = fresh.isEmpty ? all : fresh;
    final puzzle = puzzleFromGivens(
      pool[_random.nextInt(pool.length)],
      strategy.tier,
      random: _random,
    );
    return puzzle == null ? null : _forPractice(puzzle, strategy);
  }

  /// Builds a playable [Puzzle] from an 81-character board of givens by
  /// solving it with strategies up to [tier]. Returns `null` if that solve
  /// does not finish, so the puzzle is not a [tier] puzzle any more (the
  /// solver changed since it was bundled).
  static Puzzle? puzzleFromGivens(
    String givens,
    Difficulty tier, {
    Random? random,
  }) {
    final initial = Board.fromString(givens);
    final result = Solver().solve(
      initial,
      useBacktracking: false,
      maxTier: tier,
    );
    if (!result.isSolved || result.difficulty != tier) return null;
    final solution = initial.clone();
    for (final step in result.steps) {
      for (final p in step.placements) {
        solution.getCell(p.row, p.col).setValue(p.value);
      }
    }
    return Puzzle(
      initialBoard: initial,
      solution: solution,
      board: initial.clone(),
      difficulty: tier,
      solveResult: result,
      quoteId: QuoteRepository.instance.pickQuoteId(
        tier,
        (random ?? Random()).nextInt(1 << 31),
      ),
    );
  }
}
