import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

/// Creates a board from a flat string and computes candidates.
Board boardWithCandidates(String flat) {
  final board = Board.fromString(flat);
  computeCandidates(board);
  return board;
}

/// Builds a mid-solve board: [values] is an 81-character string of placed
/// digits ('0' for empty), and [candidates] lists the pencil marks of the
/// empty cells in row-major order, one space-separated group of digits per
/// cell (e.g. `'67 29 149'`).
Board boardFromState(String values, String candidates) {
  final board = Board.fromString(values);
  final groups = candidates.split(' ');
  var g = 0;
  for (var i = 0; i < 81; i++) {
    final cell = board.getCell(i ~/ 9, i % 9);
    if (cell.isFilled) continue;
    cell.setCandidates(CandidateSet.of(groups[g++].split('').map(int.parse)));
  }
  if (g != groups.length) {
    throw ArgumentError('${groups.length} candidate groups for $g cells');
  }
  return board;
}

/// Fails if [step] places a digit that differs from [solution] or removes
/// the digit [solution] has in that cell.
void expectConsistentWith(SolveStep step, String solution) {
  for (final p in step.placements) {
    expect(
      p.value,
      int.parse(solution[p.row * 9 + p.col]),
      reason: '$step placed a wrong digit',
    );
  }
  for (final e in step.eliminations) {
    expect(
      e.value,
      isNot(int.parse(solution[e.row * 9 + e.col])),
      reason: '$step removed the solution digit',
    );
  }
}
