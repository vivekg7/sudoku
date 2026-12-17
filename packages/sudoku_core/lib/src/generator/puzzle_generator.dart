import 'dart:math';

import '../models/board.dart';
import '../models/cell.dart';
import '../models/difficulty.dart';
import '../models/puzzle.dart';
import '../quotes/quote_repository.dart';
import '../solver/candidate_helper.dart';
import '../solver/solver_engine.dart';
import 'grid_logic.dart';

/// Generates Sudoku puzzles of a target difficulty.
///
/// A puzzle's level is the tier of the hardest strategy it needs (see
/// [Solver.classifyPuzzle]), so the generator aims at that tier directly:
///
/// 1. Fill a random complete grid.
/// 2. Dig: remove clues in symmetric pairs, in random order, keeping each
///    removal that leaves the solution unique (down to the level's minimum
///    givens). This yields a chain of ever-sparser puzzles.
/// 3. Grading is roughly monotone along that chain (fewer clues never make
///    a puzzle easier), so binary-search it for the sparsest puzzle whose
///    hardest tier is still at most the target. Grading uses a solve capped
///    at the target tier, which gives up early on puzzles that are too hard,
///    and a bitmask singles check that settles most candidates instantly.
/// 4. From there, greedily try the remaining clues once more, keeping any
///    removal that stays unique and within the target tier. While still
///    below the target, a removal that overshoots after using a target-tier
///    step gets a repair attempt (see [_repair]).
/// 5. Accept the result only if its hardest tier is exactly the target and
///    the logical solve reproduces the known solution; otherwise start over
///    with a fresh grid.
///
/// Every accepted puzzle has a unique solution reachable by logic alone -
/// never by backtracking - and the step-by-step solve is cached on the
/// [Puzzle] for hints, analysis and PDF solve-order grids.
class PuzzleGenerator {
  final Random _random;
  final Solver _solver;

  /// Maximum number of fresh grids to try for one puzzle before
  /// [generate] gives up and returns `null`.
  ///
  /// An attempt is cheap (a couple of milliseconds on a desktop), and most
  /// fail fast: the share that land exactly on the requested tier ranges
  /// from about 1 in 80 (Medium - few puzzles need a triple or fish as their
  /// hardest step) to 1 in 10. The default makes failure practically
  /// impossible at every level; it bounds pathological cases rather than
  /// tuning anything.
  final int maxAttempts;

  /// The fewest givens a puzzle of each level may have: [defaultMinGivens],
  /// with any levels passed to the constructor replaced.
  final Map<Difficulty, int> minGivens;

  /// [minGivens] overrides the floor of [defaultMinGivens] for the levels it
  /// names. Strategy practice uses it to dig Beginner puzzles sparse enough
  /// that a naked single is ever needed.
  PuzzleGenerator({
    Random? random,
    this.maxAttempts = 2000,
    Map<Difficulty, int> minGivens = const {},
  }) : _random = random ?? Random(),
       _solver = Solver(),
       minGivens = {...defaultMinGivens, ...minGivens};

  /// Generates a puzzle whose hardest required strategy is in [difficulty]'s
  /// tier.
  ///
  /// Returns `null` only if no such puzzle was found within [maxAttempts]
  /// fresh grids.
  Puzzle? generate(Difficulty difficulty) {
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final solution = _generateFullBoard();
      if (solution == null) continue;

      final puzzle = _digToLevel(solution, difficulty);
      if (puzzle != null) return puzzle;
    }
    return null;
  }

  /// Generates up to [count] puzzles at [difficulty].
  ///
  /// Each puzzle gets the full [maxAttempts] budget of [generate]. If one
  /// still fails, generation stops and the puzzles made so far are returned,
  /// so this never loops forever.
  List<Puzzle> generateBatch(int count, Difficulty difficulty) {
    final puzzles = <Puzzle>[];
    while (puzzles.length < count) {
      final puzzle = generate(difficulty);
      if (puzzle == null) break;
      puzzles.add(puzzle);
    }
    return puzzles;
  }

  /// Generates a complete valid 9x9 board using randomised backtracking.
  Board? _generateFullBoard() {
    final board = Board.empty();

    // Fill diagonal boxes first - they don't constrain each other.
    for (var box = 0; box < 9; box += 4) {
      _fillBox(board, box);
    }

    computeCandidates(board);
    return _fillRemaining(board) ? board : null;
  }

  /// Fills a single 3x3 box with a random permutation of 1-9.
  void _fillBox(Board board, int box) {
    final startRow = (box ~/ 3) * 3;
    final startCol = (box % 3) * 3;
    final values = [1, 2, 3, 4, 5, 6, 7, 8, 9]..shuffle(_random);
    var i = 0;
    for (var r = startRow; r < startRow + 3; r++) {
      for (var c = startCol; c < startCol + 3; c++) {
        board.getCell(r, c).setValue(values[i++]);
      }
    }
  }

  /// Fills remaining empty cells using randomised backtracking.
  ///
  /// Uses targeted undo instead of recomputing all candidates on backtrack.
  bool _fillRemaining(Board board) {
    // Find empty cell with fewest candidates (MRV).
    int? bestRow, bestCol;
    var bestCount = 10;

    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled) continue;
        if (cell.candidates.isEmpty) return false;
        if (cell.candidates.length < bestCount) {
          bestCount = cell.candidates.length;
          bestRow = r;
          bestCol = c;
        }
      }
    }

    if (bestRow == null) return true; // All filled.

    final cell = board.getCell(bestRow, bestCol!);
    final savedCandidates = cell.candidates.copy();
    final candidates = savedCandidates.toList()..shuffle(_random);

    for (final v in candidates) {
      cell.setValue(v);

      // Remove from peers' candidates, tracking which peers changed.
      final affected = <Cell>[];
      for (final peer in board.peers(bestRow, bestCol)) {
        if (peer.candidates.contains(v)) {
          peer.removeCandidate(v);
          affected.add(peer);
        }
      }

      if (_fillRemaining(board)) return true;

      // Undo: restore cell and affected peers.
      cell.clearValue();
      cell.setCandidates(savedCandidates);
      for (final peer in affected) {
        peer.addCandidate(v);
      }
    }

    return false;
  }

  /// The fewest givens each level may have.
  ///
  /// The level itself comes from strategies alone; this floor keeps the
  /// lower levels from turning into long scanning marathons. Beginner is
  /// "just careful observation", so it keeps plenty of clues.
  static const Map<Difficulty, int> defaultMinGivens = {
    Difficulty.beginner: 40,
    Difficulty.easy: 30,
    Difficulty.medium: 22,
    Difficulty.hard: 17,
    Difficulty.expert: 17,
    Difficulty.master: 17,
  };

  /// Digs clues out of [solution] until the puzzle needs [target]'s tier.
  /// Returns `null` if this grid and dig order can't produce one.
  ///
  /// Works on flat 81-cell value lists (0 = empty); boards are only built
  /// to grade.
  Puzzle? _digToLevel(Board solutionBoard, Difficulty target) {
    final solution = [
      for (var i = 0; i < 81; i++) solutionBoard.getCell(i ~/ 9, i % 9).value,
    ];
    final minGivens = this.minGivens[target]!;
    final pairs = _symmetricPairs()..shuffle(_random);

    // Dig for uniqueness only, recording the chain of removals. For each
    // pair that would break uniqueness, remember how far the chain had got:
    // removing it from a puzzle with at least those removals is also
    // ambiguous, so the greedy pass below skips it. (Once a repair has given
    // clues back that is only a heuristic - skipping is always safe.)
    final grid = List<int>.of(solution);
    var givens = 81;
    final chain = <List<int>>[];
    final ambiguousAfter = <List<int>, int>{};
    for (final pair in pairs) {
      if (givens - pair.length < minGivens) continue;
      _clear(grid, pair);
      if (countSolutions(grid) == 1) {
        chain.add(pair);
        givens -= pair.length;
      } else {
        _restore(grid, solution, pair);
        ambiguousAfter[pair] = chain.length;
      }
    }

    // Find the sparsest point on the chain still within the target tier.
    // Invariant: the first `lo` removals stay within it, the first `hi`
    // don't. Zero removals - the full grid - trivially does.
    var kept = chain.length;
    var best = _grade(grid, solution, target);
    if (!best.within) {
      var lo = 0;
      var hi = chain.length;
      var loGrade = const _Grade.singles();
      while (hi - lo > 1) {
        final mid = (lo + hi) ~/ 2;
        final prefix = List<int>.of(solution);
        for (final pair in chain.take(mid)) {
          _clear(prefix, pair);
        }
        final g = _grade(prefix, solution, target);
        if (g.within) {
          lo = mid;
          loGrade = g;
        } else {
          hi = mid;
        }
      }
      kept = lo;
      for (final pair in chain.skip(kept)) {
        _restore(grid, solution, pair);
        givens += pair.length;
      }
      best = loGrade;
    }

    // Greedily remove any remaining clue that keeps the puzzle unique and
    // within the target tier. While the puzzle is still below the target,
    // a removal that overshoots gets one chance at repair.
    for (final pair in pairs) {
      if (grid[pair.first] == 0) continue;
      if (givens - pair.length < minGivens) continue;
      final knownAmbiguous = ambiguousAfter[pair];
      if (knownAmbiguous != null && knownAmbiguous <= kept) continue;
      _clear(grid, pair);
      if (countSolutions(grid) != 1) {
        _restore(grid, solution, pair);
        continue;
      }
      final g = _grade(grid, solution, target);
      if (g.within) {
        best = g;
        givens -= pair.length;
        continue;
      }
      if (best.tier != target && g.tier == target && g.sound) {
        final repaired = _repair(grid, solution, pairs, g.placed, target);
        if (repaired != null) {
          best = repaired.grade;
          givens += repaired.added - pair.length;
          continue;
        }
      }
      _restore(grid, solution, pair);
    }

    if (best.tier != target) return null;

    // Grading took shortcuts; record the full step-by-step solve for hints,
    // analysis and PDF solve order. Same strategies in the same order, so
    // it agrees with the grade.
    final initialBoard = _toBoard(grid);
    final result = _solver.solve(
      initialBoard,
      useBacktracking: false,
      maxTier: target,
    );
    if (!result.isSolved || result.difficulty != target) return null;
    for (final step in result.steps) {
      for (final p in step.placements) {
        if (solution[p.row * 9 + p.col] != p.value) return null;
      }
    }

    final quoteId = QuoteRepository.instance.pickQuoteId(
      target,
      _random.nextInt(1 << 31),
    );

    return Puzzle(
      initialBoard: initialBoard,
      solution: solutionBoard,
      board: initialBoard.clone(),
      difficulty: target,
      solveResult: result,
      quoteId: quoteId,
    );
  }

  /// Tries to turn a puzzle that is too hard into one exactly at [target].
  ///
  /// [grid]'s tier-capped solve used a [target]-tier step, then got stuck
  /// with the cells outside [placed] unsolved: the puzzle has the deduction
  /// we want plus something harder later on. Giving back one pair of those
  /// unsolved cells sometimes removes the need for the harder step while
  /// keeping the target one - the middle tiers are rarely hit by removing
  /// clues alone.
  ///
  /// On success [grid] keeps the added pair. Adding clues never breaks
  /// uniqueness.
  ({_Grade grade, int added})? _repair(
    List<int> grid,
    List<int> solution,
    List<List<int>> pairs,
    Set<int> placed,
    Difficulty target,
  ) {
    for (final pair in pairs) {
      if (grid[pair.first] != 0) continue;
      if (pair.every(placed.contains)) continue;
      _restore(grid, solution, pair);
      final g = _grade(grid, solution, target);
      if (g.within && g.tier == target) return (grade: g, added: pair.length);
      _clear(grid, pair);
    }
    return null;
  }

  /// Grades [grid] using strategies up to [maxTier].
  ///
  /// Most candidate puzzles need only singles, so a bitmask singles check
  /// answers those without running the step solver.
  _Grade _grade(List<int> grid, List<int> solution, Difficulty maxTier) {
    if (solvesWithSingles(grid)) return const _Grade.singles();
    if (maxTier == Difficulty.beginner) {
      return const _Grade(within: false, tier: Difficulty.beginner);
    }
    final result = _solver.solve(
      _toBoard(grid),
      useBacktracking: false,
      maxTier: maxTier,
    );
    // Check every placement against the known solution. This guards
    // against a strategy making an unsound deduction: such a puzzle is
    // rejected rather than shipped with a wrong solve path.
    final placed = <int>{};
    var sound = true;
    for (final step in result.steps) {
      for (final p in step.placements) {
        final i = p.row * 9 + p.col;
        if (solution[i] != p.value) sound = false;
        placed.add(i);
      }
    }
    return _Grade(
      within: result.isSolved && sound,
      tier: result.difficulty,
      sound: sound,
      placed: placed,
    );
  }

  static void _clear(List<int> grid, List<int> pair) {
    for (final i in pair) {
      grid[i] = 0;
    }
  }

  static void _restore(List<int> grid, List<int> solution, List<int> pair) {
    for (final i in pair) {
      grid[i] = solution[i];
    }
  }

  /// All cell indices grouped in pairs under 180° rotational symmetry (the
  /// centre cell is on its own).
  static List<List<int>> _symmetricPairs() => [
    for (var i = 0; i <= 40; i++) [i, if (i != 40) 80 - i],
  ];

  /// A board whose filled cells are givens.
  static Board _toBoard(List<int> grid) => Board.fromValues([
    for (var r = 0; r < 9; r++) grid.sublist(r * 9, r * 9 + 9),
  ]);
}

/// The outcome of grading a candidate puzzle against a tier cap.
class _Grade {
  /// Whether the capped solve finished, and soundly.
  final bool within;

  /// The tier of the hardest strategy the capped solve used.
  final Difficulty tier;

  /// Whether every placement matched the solution.
  final bool sound;

  /// Cells the capped solve placed before finishing or getting stuck.
  final Set<int> placed;

  const _Grade({
    required this.within,
    required this.tier,
    this.sound = true,
    this.placed = const {},
  });

  /// Solved by singles alone.
  const _Grade.singles() : this(within: true, tier: Difficulty.beginner);
}
