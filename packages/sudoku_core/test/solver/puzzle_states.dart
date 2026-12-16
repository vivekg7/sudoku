import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

/// Every logical strategy, keyed by a readable name, in roughly the order
/// a human would reach for them. Independent of the solver engine's own
/// list so property tests keep covering every strategy even if the engine
/// reorders or drops one.
final Map<String, Strategy> allStrategies = {
  'Hidden Single': HiddenSingle(),
  'Naked Single': NakedSingle(),
  'Pointing': Pointing(),
  'Box/Line Reduction': BoxLineReduction(),
  'Naked Pair': NakedSubset(2),
  'Hidden Pair': HiddenSubset(2),
  'Naked Triple': NakedSubset(3),
  'Hidden Triple': HiddenSubset(3),
  'Naked Quad': NakedSubset(4),
  'Hidden Quad': HiddenSubset(4),
  'X-Wing': Fish(2),
  'Swordfish': Fish(3),
  'Jellyfish': Fish(4),
  'XY-Wing': XYWing(),
  'XYZ-Wing': XYZWing(),
  'Unique Rectangle': UniqueRectangle(),
  'Simple Coloring': SimpleColoring(),
  'X-Chain': XChain(),
  'XY-Chain': XYChain(),
  'AIC': AIC(),
  'Forcing Chain': ForcingChain(),
  'ALS': AlmostLockedSet(),
  'Sue de Coq': SueDeCoq(),
};

/// A random complete, valid grid as an 81-character string.
String randomSolution(Random rng) {
  final grid = List<int>.filled(81, 0);

  bool fits(int i, int v) {
    final r = i ~/ 9, c = i % 9;
    for (var k = 0; k < 9; k++) {
      if (grid[r * 9 + k] == v || grid[k * 9 + c] == v) return false;
    }
    final br = r ~/ 3 * 3, bc = c ~/ 3 * 3;
    for (var rr = br; rr < br + 3; rr++) {
      for (var cc = bc; cc < bc + 3; cc++) {
        if (grid[rr * 9 + cc] == v) return false;
      }
    }
    return true;
  }

  bool fill(int i) {
    if (i == 81) return true;
    for (final v in [1, 2, 3, 4, 5, 6, 7, 8, 9]..shuffle(rng)) {
      if (!fits(i, v)) continue;
      grid[i] = v;
      if (fill(i + 1)) return true;
    }
    grid[i] = 0;
    return false;
  }

  fill(0);
  return grid.join();
}

/// Removes givens from [solution] in random order for as long as the
/// puzzle keeps a unique solution. Minimal puzzles are the hardest the
/// grid allows, so they exercise the advanced strategies.
Board minimalPuzzle(String solution, Random rng) {
  final values = solution.split('').toList();
  for (final i in List.generate(81, (i) => i)..shuffle(rng)) {
    final saved = values[i];
    values[i] = '0';
    if (Backtracking.countSolutions(Board.fromString(values.join())) != 1) {
      values[i] = saved;
    }
  }
  return Board.fromString(values.join());
}

/// Applies [step] to [board]: placements clear the digit from peers.
void applyStep(Board board, SolveStep step) {
  for (final p in step.placements) {
    board.getCell(p.row, p.col).setValue(p.value);
    board.removeCandidateFromPeers(p.row, p.col, p.value);
  }
  for (final e in step.eliminations) {
    board.getCell(e.row, e.col).removeCandidate(e.value);
  }
}

/// Whether [step] agrees with [solution] (no wrong placement, no removal
/// of the solution digit).
bool isConsistent(SolveStep step, String solution) {
  int digit(int r, int c) => int.parse(solution[r * 9 + c]);
  return step.placements.every((p) => digit(p.row, p.col) == p.value) &&
      step.eliminations.every((e) => digit(e.row, e.col) != e.value);
}

/// Walks [puzzles] seeded random minimal puzzles from start to finish and
/// calls [visit] with every intermediate board (candidates filled in) and
/// the puzzle's solution.
///
/// Between visits the board advances by the first strategy, in
/// [allStrategies] order, whose step agrees with the solution, or by
/// placing one correct digit if none does. A wrong step from a strategy
/// under test therefore never corrupts later states.
void forEachSolveState(
  int puzzles,
  int seed,
  void Function(Board state, String solution) visit,
) {
  final rng = Random(seed);
  for (var p = 0; p < puzzles; p++) {
    final solution = randomSolution(rng);
    final board = minimalPuzzle(solution, rng);
    computeCandidates(board);

    while (!board.isSolved) {
      visit(board, solution);

      SolveStep? next;
      for (final strategy in allStrategies.values) {
        final step = strategy.apply(board);
        if (step != null && isConsistent(step, solution)) {
          next = step;
          break;
        }
      }
      next ??= _placeOneDigit(board, solution);
      applyStep(board, next);
    }
  }
}

SolveStep _placeOneDigit(Board board, String solution) {
  for (var i = 0; i < 81; i++) {
    final cell = board.getCell(i ~/ 9, i % 9);
    if (cell.isEmpty) {
      return SolveStep(
        strategy: StrategyType.backtracking,
        placements: [Placement(cell.row, cell.col, int.parse(solution[i]))],
      );
    }
  }
  throw StateError('board is already full');
}
