import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

/// Builds a board from sparse candidates; with [transpose] every cell
/// (r, c) is placed at (c, r), turning rows into columns.
Board _build(Map<(int, int), List<int>> cells, {bool transpose = false}) {
  final board = Board.empty();
  cells.forEach((pos, cands) {
    final (r, c) = transpose ? (pos.$2, pos.$1) : pos;
    board.getCell(r, c).setCandidates(CandidateSet.of(cands));
  });
  return board;
}

Elimination _elim(int r, int c, int v, {bool transpose = false}) =>
    transpose ? Elimination(c, r, v) : Elimination(r, c, v);

void main() {
  group('UniqueRectangle', () {
    final strategy = UniqueRectangle();

    for (final transpose in [false, true]) {
      final floor = transpose ? 'column' : 'row';

      test('Type 1 with a $floor floor', () {
        final board = _build({
          (0, 0): [3, 7],
          (0, 3): [3, 7],
          (1, 0): [3, 7],
          (1, 3): [3, 7, 9],
        }, transpose: transpose);

        final step = strategy.apply(board);
        expect(step?.strategy, StrategyType.uniqueRectangleType1);
        expect(step!.eliminations.toSet(), {
          _elim(1, 3, 3, transpose: transpose),
          _elim(1, 3, 7, transpose: transpose),
        });
      });

      test('Type 2 with a $floor floor', () {
        final board = _build({
          (0, 0): [3, 7],
          (0, 3): [3, 7],
          (1, 0): [3, 5, 7],
          (1, 3): [3, 5, 7],
          (1, 5): [5, 9],
          (4, 0): [5, 9], // sees only one roof
        }, transpose: transpose);

        final step = strategy.apply(board);
        expect(step?.strategy, StrategyType.uniqueRectangleType2);
        expect(step!.eliminations, [_elim(1, 5, 5, transpose: transpose)]);
      });

      test('Type 3 naked triple with a $floor floor', () {
        // Roof extras {1,2} plus R2C6 {1,6} and R2C8 {2,6} lock {1,2,6}
        // into row 2 (column 2 when transposed).
        final board = _build({
          (0, 0): [3, 7],
          (0, 3): [3, 7],
          (1, 0): [1, 3, 7],
          (1, 3): [2, 3, 7],
          (1, 5): [1, 6],
          (1, 7): [2, 6],
          (1, 8): [4, 6, 8],
          (1, 1): [4, 8, 9],
        }, transpose: transpose);

        final step = strategy.apply(board);
        expect(step?.strategy, StrategyType.uniqueRectangleType3);
        expect(step!.eliminations, [_elim(1, 8, 6, transpose: transpose)]);
      });

      test('Type 4 with a $floor floor', () {
        // 3 fits only in the roofs within their shared line.
        final board = _build({
          (0, 0): [3, 7],
          (0, 3): [3, 7],
          (1, 0): [3, 5, 7],
          (1, 3): [3, 7, 8],
          (1, 1): [4, 6],
          (1, 2): [6, 9],
          (1, 4): [4, 9],
          (1, 5): [2, 9],
          (1, 6): [2, 6],
          (1, 7): [4, 9],
          (1, 8): [2, 6],
          // Box 1 holds another 3, so the box doesn't lock it.
          (2, 1): [3, 4],
        }, transpose: transpose);

        final step = strategy.apply(board);
        expect(step?.strategy, StrategyType.uniqueRectangleType4);
        expect(step!.eliminations.toSet(), {
          _elim(1, 0, 7, transpose: transpose),
          _elim(1, 3, 7, transpose: transpose),
        });
      });
    }

    test('Type 4 when 7 is locked in the box the roofs share', () {
      // Floor R1C1/R1C2 {3,7} (box 1); roofs R4C1/R4C2 (box 4). Row 4
      // has other 3s and 7s, but box 4 has 7 only in the roofs, so one
      // roof is 7 and neither roof may be 3.
      final board = _build({
        (0, 0): [3, 7],
        (0, 1): [3, 7],
        (3, 0): [3, 5, 7],
        (3, 1): [3, 7, 8],
        (3, 5): [3, 7, 9],
        (3, 8): [3, 7, 9],
        (4, 0): [1, 2, 3],
        (5, 2): [1, 2, 3],
      });

      final step = strategy.apply(board);
      expect(step?.strategy, StrategyType.uniqueRectangleType4);
      expect(step!.eliminations.toSet(), {
        const Elimination(3, 0, 3),
        const Elimination(3, 1, 3),
      });
    });

    test('ignores a rectangle within a single band and stack', () {
      // All four corners in box 1: not a deadly pattern (a box needs
      // both digits once, so the swap is not free).
      final board = _build({
        (0, 0): [3, 7],
        (0, 1): [3, 7],
        (1, 0): [3, 7],
        (1, 1): [3, 7, 9],
      });
      expect(strategy.apply(board), isNull);
    });

    // Valid UR needs exactly 2 boxes. Use rows 0,1 (same box band) with
    // cols 0,3: (0,0) box 0, (0,3) box 1, (1,0) box 0, (1,3) box 1.

    test('Type 1: eliminates UR candidates from non-bi-value roof', () {
      final board = Board.empty();

      // Floor: R1C1 {3,7}, R1C4 {3,7} - row 0, boxes 0 and 1.
      // Roof: R2C1 {3,7} (bi-value), R2C4 {3,7,9} (has extra).
      // Type 1: eliminate 3 and 7 from R2C4.
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(0, 3).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(1, 0).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(1, 3).setCandidates(CandidateSet.of([3, 7, 9]));

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.uniqueRectangleType1);
      expect(step.eliminations, isNotEmpty);

      for (final e in step.eliminations) {
        expect(e.row, 1);
        expect(e.col, 3);
        expect([3, 7], contains(e.value));
      }
    });

    test('Type 2: eliminates extra candidate from common peers', () {
      final board = Board.empty();

      // Floor: R1C1 {3,7}, R1C4 {3,7}.
      // Roof: R2C1 {3,7,5}, R2C4 {3,7,5} - both have extra candidate 5.
      // Eliminate 5 from cells seeing both roof cells.
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(0, 3).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(1, 0).setCandidates(CandidateSet.of([3, 7, 5]));
      board.getCell(1, 3).setCandidates(CandidateSet.of([3, 7, 5]));

      // Cells in row 1 that see both roof cells and have candidate 5.
      board.getCell(1, 1).setCandidates(CandidateSet.of([5, 8]));
      board.getCell(1, 5).setCandidates(CandidateSet.of([5, 9]));

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.uniqueRectangleType2);
      expect(step.eliminations, isNotEmpty);

      for (final e in step.eliminations) {
        expect(e.value, 5);
      }
    });

    test('Type 4: locked candidate eliminates other UR value from roof', () {
      final board = Board.empty();

      // Floor: R1C1 {3,7}, R1C4 {3,7}.
      // Roof: R2C1 {3,7,5}, R2C4 {3,7,8}.
      // If 3 only appears in the roof cells within row 1,
      // then 3 is locked and 7 can be eliminated from both roofs.
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(0, 3).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(1, 0).setCandidates(CandidateSet.of([3, 7, 5]));
      board.getCell(1, 3).setCandidates(CandidateSet.of([3, 7, 8]));

      // No other cell in row 1 has candidate 3.
      // Avoid extras {5,8} forming a naked pair with any cell (prevents Type 3).
      board.getCell(1, 1).setCandidates(CandidateSet.of([4, 6]));
      board.getCell(1, 2).setCandidates(CandidateSet.of([6, 9]));
      board.getCell(1, 4).setCandidates(CandidateSet.of([4, 9]));
      board.getCell(1, 5).setCandidates(CandidateSet.of([2, 9]));
      board.getCell(1, 6).setCandidates(CandidateSet.of([2, 6]));
      board.getCell(1, 7).setCandidates(CandidateSet.of([4, 9]));
      board.getCell(1, 8).setCandidates(CandidateSet.of([2, 6]));

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.uniqueRectangleType4);
      expect(step.eliminations, isNotEmpty);

      // Should eliminate 7 from both roof cells.
      for (final e in step.eliminations) {
        expect(e.value, 7);
        expect(e.row, 1);
        expect([0, 3], contains(e.col));
      }
    });

    test('returns null when no UR pattern exists', () {
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 7]));
      board
          .getCell(0, 3)
          .setCandidates(CandidateSet.of([3, 8])); // different candidates

      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
