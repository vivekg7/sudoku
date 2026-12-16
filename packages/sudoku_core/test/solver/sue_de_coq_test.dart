import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

import 'strategy_test_helper.dart';

Board _build(Map<(int, int), List<int>> cells, {Map<(int, int), int>? values}) {
  final board = Board.empty();
  values?.forEach((pos, v) => board.getCell(pos.$1, pos.$2).setValue(v));
  cells.forEach((pos, cands) {
    board.getCell(pos.$1, pos.$2).setCandidates(CandidateSet.of(cands));
  });
  return board;
}

void main() {
  final strategy = SueDeCoq();

  group('Sue de Coq', () {
    test('basic form: two cells, four digits, a bi-value cell each side', () {
      // Box 1 ∩ row 1: R1C1 {1,2,3} and R1C2 {1,2,4} hold {1,2,3,4}.
      // Row 1 has R1C6 {1,2}; box 1 has R3C2 {3,4}. These four cells hold
      // four different digits, so 1 and 2 stay in row 1 and 3 and 4 stay
      // in box 1.
      final board = _build(
        {
          (0, 0): [1, 2, 3],
          (0, 1): [1, 2, 4],
          (0, 5): [1, 2],
          (2, 1): [3, 4],
          // Rest of row 1.
          (0, 3): [1, 5, 6],
          (0, 4): [2, 7],
          (0, 6): [3, 8],
          // Rest of box 1.
          (1, 0): [3, 5],
          (1, 1): [4, 6, 7],
          (2, 0): [1, 4, 9],
        },
        values: {(0, 2): 9},
      );

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.sueDeCoq);
      expect(step.eliminations.toSet(), {
        const Elimination(0, 3, 1),
        const Elimination(0, 4, 2),
        const Elimination(1, 0, 3),
        const Elimination(1, 1, 4),
        const Elimination(2, 0, 4),
      });
      expect(step.involvedCells.toSet(), {
        (row: 0, col: 0),
        (row: 0, col: 1),
        (row: 0, col: 5),
        (row: 2, col: 1),
      });
    });

    test('extended form: a two-cell almost locked set in the column', () {
      // Box 1 ∩ column 1: R1C1 {1,2,3}, R2C1 {1,2,4,5} hold {1,..,5}.
      // Column 1 has the ALS R5C1 {1,5}, R6C1 {2,5} ({1,2,5}); box 1 has
      // R2C3 {3,4}. 5 cells, 5 digits, no digit shared by the two sides.
      final board = _build(
        {
          (0, 0): [1, 2, 3],
          (1, 0): [1, 2, 4, 5],
          (4, 0): [1, 5],
          (5, 0): [2, 5],
          (1, 2): [3, 4],
          (7, 0): [1, 7], // rest of column: loses 1
          (8, 0): [3, 8], // keeps 3 (3 may sit in the box cell)
          (0, 1): [3, 8], // rest of box: loses 3
          (2, 2): [5, 9], // keeps 5 (5 is placed in the column)
        },
        values: {(2, 0): 6},
      );

      final step = strategy.apply(board);
      expect(step, isNotNull);
      // Line digits: A {1,2,5} ∪ (V \ {3,4}) = {1,2,5}.
      // Box digits: B {3,4} ∪ (V \ {1,2,5}) = {3,4}.
      expect(step!.eliminations.toSet(), {
        const Elimination(7, 0, 1),
        const Elimination(0, 1, 3),
      });
    });

    test('a digit in neither set is removed from both houses', () {
      // R1C1 {1,3,9}, R1C2 {1,3,4}, R1C3 {2,9}: V = {1,2,3,4,9}, five
      // digits for three cells. R1C7 {1,2} (row) and R2C2 {3,4} (box)
      // absorb two each, leaving 9 to the intersection, so 9 goes from
      // the rest of the row and from the rest of the box.
      final board = _build({
        (0, 0): [1, 3, 9],
        (0, 1): [1, 3, 4],
        (0, 2): [2, 9],
        (0, 6): [1, 2],
        (1, 1): [3, 4],
        (0, 8): [9, 5],
        (2, 2): [9, 6],
      });

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(
        step!.eliminations.toSet(),
        containsAll(const [Elimination(0, 8, 9), Elimination(2, 2, 9)]),
      );
    });

    test('real puzzle state', () {
      // Captured from a generated puzzle. Box 6 ∩ row 6: R6C7 and R6C9
      // together hold {3,6,7,8}; R6C1 {7,8} in row 6 and R4C8 {3,6} in
      // box 6 split them: 7 and 8 stay in row 6, 3 and 6 in box 6.
      const solution =
          '428135679139746285576928413894352761653871942'
          '712694358367519824285463197941287536';
      final board = boardFromState(
        '428000679139746080576928413094052000653070940'
            '012004050007019004005400100941200000',
        '135 3 135 25 25 78 1368 378 36 1678 18 1 128 78 368 3689 378 '
            '678 238 68 3568 2358 236 238 68 368 37 2369 2678 368 357 '
            '3578 36 5678',
      );

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expectConsistentWith(step!, solution);
      expect(step.eliminations.toSet(), {
        const Elimination(5, 3, 8),
        const Elimination(5, 4, 8),
        const Elimination(3, 6, 3),
        const Elimination(3, 8, 6),
      });
      expect(step.involvedCells.toSet(), {
        (row: 5, col: 6),
        (row: 5, col: 8),
        (row: 5, col: 0),
        (row: 3, col: 7),
      });
    });

    test('does not report plain pointing as Sue de Coq', () {
      // Regression: the old implementation removed a digit from the rest
      // of the line whenever it was absent from the rest of the box -
      // that is Pointing, not Sue de Coq, and needs no almost locked sets.
      final board = _build(
        {
          (0, 0): [1, 2, 3],
          (0, 1): [1, 2, 4],
          (0, 3): [3, 5],
          (0, 4): [6, 7],
          (1, 0): [4, 5],
          (1, 1): [6, 7],
          (2, 0): [7, 8],
        },
        values: {(0, 2): 9},
      );
      expect(strategy.apply(board), isNull);
    });

    test('requires the two sets to share no digit', () {
      // Same as the basic form but the box cell is {2,4}: a 2 in both the
      // row cell and the box cell breaks the count.
      final board = _build(
        {
          (0, 0): [1, 2, 3],
          (0, 1): [1, 2, 4],
          (0, 5): [1, 2],
          (2, 1): [2, 4],
          (0, 3): [1, 5, 6],
          (1, 0): [3, 5],
        },
        values: {(0, 2): 9},
      );
      expect(strategy.apply(board), isNull);
    });

    test('returns null when no pattern exists', () {
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([1, 2, 3, 4, 5]));
      board.getCell(0, 1).setCandidates(CandidateSet.of([1, 2, 3, 4, 5]));

      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
