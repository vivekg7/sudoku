import '../../models/board.dart';
import '../../models/candidate_set.dart';
import '../../models/cell.dart';
import '../solve_step.dart';
import '../strategy.dart';
import '../strategy_type.dart';
import '../strategy_utils.dart';

/// Unique Rectangle: four unsolved cells at the corners of a rectangle
/// (two rows, two columns, exactly two boxes) that could all hold the same
/// two digits {x, y}. If they were left with only those two digits the
/// puzzle would have two solutions - the x's and y's could be swapped - so
/// some cell must break the pattern.
///
/// **Assumption:** the puzzle has exactly one solution. Every puzzle the
/// app generates does; these deductions are not valid on a puzzle with
/// several solutions.
///
/// The two *floor* cells hold only {x, y} and share a row or a column; the
/// two *roof* cells are the opposite side, holding {x, y} plus extras.
/// - Type 1: one roof is also just {x, y} - the other roof can't be x or y.
/// - Type 2: both roofs have the same single extra z - one of them is z, so
///   z goes from every cell that sees both roofs.
/// - Type 3: the roof extras act as one virtual cell that forms a naked
///   subset with other cells of a house both roofs share.
/// - Type 4: in a house both roofs share, x (or y) fits only in the roofs -
///   so one roof is x, and neither roof may be y.
class UniqueRectangle extends Strategy {
  @override
  SolveStep? apply(Board board) {
    final biCells = <Cell>[];
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isEmpty && cell.candidates.length == 2) biCells.add(cell);
      }
    }

    // Every pair of identical bi-value cells in one row or one column is a
    // possible floor; the roof is the parallel row or column.
    for (var i = 0; i < biCells.length; i++) {
      for (var j = i + 1; j < biCells.length; j++) {
        final a = biCells[i];
        final b = biCells[j];
        if (!_sameCandidates(a, b)) continue;
        final sameRow = a.row == b.row;
        if (!sameRow && a.col != b.col) continue;

        final pair = a.candidates.toList();
        final x = pair[0];
        final y = pair[1];

        for (var line = 0; line < 9; line++) {
          if (line == (sameRow ? a.row : a.col)) continue;
          final roof1 = sameRow
              ? board.getCell(line, a.col)
              : board.getCell(a.row, line);
          final roof2 = sameRow
              ? board.getCell(line, b.col)
              : board.getCell(b.row, line);

          if (roof1.isFilled || roof2.isFilled) continue;
          if (!roof1.candidates.contains(x) || !roof1.candidates.contains(y)) {
            continue;
          }
          if (!roof2.candidates.contains(x) || !roof2.candidates.contains(y)) {
            continue;
          }
          if ({a.box, b.box, roof1.box, roof2.box}.length != 2) continue;

          final step = _classifyAndSolve(board, a, b, roof1, roof2, x, y);
          if (step != null) return step;
        }
      }
    }
    return null;
  }

  SolveStep? _classifyAndSolve(
    Board board,
    Cell floor1,
    Cell floor2,
    Cell roof1,
    Cell roof2,
    int x,
    int y,
  ) {
    final ur = [floor1, floor2, roof1, roof2];
    final involved = [for (final c in ur) (row: c.row, col: c.col)];

    return _type1(floor1, floor2, roof1, roof2, x, y, involved) ??
        _type2(board, ur, roof1, roof2, x, y, involved) ??
        _type3(board, roof1, roof2, x, y, involved) ??
        _type4(board, roof1, roof2, x, y, involved);
  }

  SolveStep? _type1(
    Cell floor1,
    Cell floor2,
    Cell roof1,
    Cell roof2,
    int x,
    int y,
    List<({int row, int col})> involved,
  ) {
    for (final (biRoof, otherRoof) in [(roof1, roof2), (roof2, roof1)]) {
      if (biRoof.candidates.length != 2 || otherRoof.candidates.length <= 2) {
        continue;
      }
      return SolveStep(
        strategy: StrategyType.uniqueRectangleType1,
        eliminations: [
          Elimination(otherRoof.row, otherRoof.col, x),
          Elimination(otherRoof.row, otherRoof.col, y),
        ],
        involvedCells: involved,
        description:
            'UR Type 1: {$x,$y} at '
            '${_cellName(floor1)},${_cellName(floor2)},'
            '${_cellName(biRoof)} → eliminate from '
            '${_cellName(otherRoof)}',
      );
    }
    return null;
  }

  SolveStep? _type2(
    Board board,
    List<Cell> ur,
    Cell roof1,
    Cell roof2,
    int x,
    int y,
    List<({int row, int col})> involved,
  ) {
    if (roof1.candidates.length != 3 || !_sameCandidates(roof1, roof2)) {
      return null;
    }
    final z = roof1.candidates.firstWhere((v) => v != x && v != y);

    final eliminations = <Elimination>[];
    for (final cell in board.peers(roof1.row, roof1.col)) {
      if (ur.contains(cell) || !cell.candidates.contains(z)) continue;
      if (isPeer(cell.row, cell.col, roof2.row, roof2.col)) {
        eliminations.add(Elimination(cell.row, cell.col, z));
      }
    }
    if (eliminations.isEmpty) return null;

    return SolveStep(
      strategy: StrategyType.uniqueRectangleType2,
      eliminations: eliminations,
      involvedCells: involved,
      description:
          'UR Type 2: {$x,$y} rectangle, both roofs have $z '
          '→ eliminate $z from common peers',
    );
  }

  SolveStep? _type3(
    Board board,
    Cell roof1,
    Cell roof2,
    int x,
    int y,
    List<({int row, int col})> involved,
  ) {
    // One roof must hold an extra, so the roofs together behave like one
    // cell whose candidates are the extras.
    final extras = roof1.candidates
        .union(roof2.candidates)
        .difference(CandidateSet.of([x, y]));
    if (extras.isEmpty) return null;

    for (final (house, name) in _sharedHouses(board, roof1, roof2)) {
      final others = [
        for (final c in house)
          if (c.isEmpty && c.candidates.isNotEmpty && c != roof1 && c != roof2)
            c,
      ];
      // A naked subset of k real cells plus the virtual cell: k + 1
      // digits in k + 1 "cells".
      for (var k = 1; k <= 3 && k < others.length; k++) {
        for (final combo in combinations(others, k)) {
          final digits = extras.copy();
          for (final c in combo) {
            digits.addAll(c.candidates);
          }
          if (digits.length != k + 1) continue;

          final eliminations = <Elimination>[
            for (final c in others)
              if (!combo.contains(c))
                for (final v in digits)
                  if (c.candidates.contains(v)) Elimination(c.row, c.col, v),
          ];
          if (eliminations.isEmpty) continue;

          final subset = digits.toList();
          return SolveStep(
            strategy: StrategyType.uniqueRectangleType3,
            eliminations: eliminations,
            involvedCells: [
              ...involved,
              for (final c in combo) (row: c.row, col: c.col),
            ],
            description:
                'UR Type 3: roof extras {${extras.join(',')}} with '
                '${combo.map(_cellName).join(',')} form a naked set '
                '{${subset.join(',')}} in $name',
          );
        }
      }
    }
    return null;
  }

  SolveStep? _type4(
    Board board,
    Cell roof1,
    Cell roof2,
    int x,
    int y,
    List<({int row, int col})> involved,
  ) {
    for (final (house, name) in _sharedHouses(board, roof1, roof2)) {
      for (final (v, other) in [(x, y), (y, x)]) {
        final locked = house.every(
          (c) => c == roof1 || c == roof2 || !c.candidates.contains(v),
        );
        if (!locked) continue;

        // v must go in one roof. If the other roof were `other`, the four
        // corners would be the deadly pattern - so neither roof is `other`.
        final eliminations = [
          for (final roof in [roof1, roof2])
            if (roof.candidates.contains(other))
              Elimination(roof.row, roof.col, other),
        ];
        if (eliminations.isEmpty) continue;

        return SolveStep(
          strategy: StrategyType.uniqueRectangleType4,
          eliminations: eliminations,
          involvedCells: involved,
          description:
              'UR Type 4: $v only fits in the roof cells of $name '
              '→ eliminate $other from roof cells',
        );
      }
    }
    return null;
  }

  /// The houses (row, column, box) that contain both roof cells.
  List<(List<Cell>, String)> _sharedHouses(Board board, Cell a, Cell b) => [
    if (a.row == b.row) (board.getRow(a.row), 'row ${a.row + 1}'),
    if (a.col == b.col) (board.getColumn(a.col), 'column ${a.col + 1}'),
    if (a.box == b.box) (board.getBox(a.box), 'box ${a.box + 1}'),
  ];

  bool _sameCandidates(Cell a, Cell b) =>
      a.candidates.bits == b.candidates.bits;

  String _cellName(Cell c) => 'R${c.row + 1}C${c.col + 1}';
}
