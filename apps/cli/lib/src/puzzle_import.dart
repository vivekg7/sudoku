import 'package:sudoku_core/sudoku_core.dart';

/// Why an imported puzzle string was rejected; [message] is meant for the
/// user.
class ImportException implements Exception {
  final String message;
  ImportException(this.message);

  @override
  String toString() => message;
}

/// Builds a playable puzzle from an 81-cell string, row by row: digits
/// 1-9 for givens, `0` or `.` for empty cells. Whitespace is ignored, so a
/// grid pasted over several lines works too.
///
/// Throws [ImportException] unless the puzzle is well formed, its givens
/// don't break the rules, and it has exactly one solution.
Puzzle importPuzzle(String input) {
  final cells = input.replaceAll(RegExp(r'\s'), '');

  for (var i = 0; i < cells.length; i++) {
    if (!'0123456789.'.contains(cells[i])) {
      throw ImportException(
        'Invalid character "${cells[i]}" at position ${i + 1}. '
        'Use digits 1-9 for givens and 0 or . for empty cells.',
      );
    }
  }
  if (cells.length != 81) {
    throw ImportException(
      'A puzzle needs exactly 81 cells; this one has ${cells.length}.',
    );
  }

  final board = Board.fromString(cells);
  final conflict = _firstConflict(board);
  if (conflict != null) throw ImportException(conflict);
  if (!cells.contains(RegExp('[0.]'))) {
    throw ImportException('This puzzle is already complete.');
  }

  // countSolutions works from candidates, so fill them in first.
  final candidates = board.clone();
  computeCandidates(candidates);
  switch (Backtracking.countSolutions(candidates, limit: 2)) {
    case 0:
      throw ImportException('This puzzle has no solution.');
    case > 1:
      throw ImportException(
        'This puzzle has more than one solution; a proper sudoku has '
        'exactly one.',
      );
  }

  final result = Solver().solve(board);
  final solution = board.clone();
  for (final step in result.steps) {
    for (final p in step.placements) {
      solution.getCell(p.row, p.col).setValue(p.value);
    }
  }

  return Puzzle(
    initialBoard: board,
    solution: solution,
    board: board.clone(),
    difficulty: result.difficulty,
    solveResult: result,
  );
}

/// Describes the first pair of givens that share a row, column or box.
String? _firstConflict(Board board) {
  String? check(List<Cell> cells, String unit) {
    final seen = <int>{};
    for (final cell in cells) {
      if (cell.isEmpty) continue;
      if (!seen.add(cell.value)) return 'Two ${cell.value}s in $unit.';
    }
    return null;
  }

  for (var i = 0; i < 9; i++) {
    final conflict =
        check(board.getRow(i), 'row ${i + 1}') ??
        check(board.getColumn(i), 'column ${i + 1}') ??
        check(board.getBox(i), 'box ${i + 1}');
    if (conflict != null) return conflict;
  }
  return null;
}
