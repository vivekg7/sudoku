import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

import 'strategy_test_helper.dart';

void main() {
  final strategy = ForcingChain();

  group('Forcing Chain', () {
    test('finds forced value when all branches agree', () {
      final board = Board.empty();

      // Cell (0,0) has {1,2}. If we set 1, all peers lose 1.
      // Cell (0,1) has {1} only → setting (0,0)=1 removes 1 from (0,1) → empty → contradiction.
      // So candidate 1 at (0,0) leads to contradiction → eliminate 1.
      board.getCell(0, 0).setCandidates(CandidateSet.of([1, 2]));
      board
          .getCell(0, 1)
          .setCandidates(CandidateSet.of([1])); // only candidate is 1

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.forcingChain);

      // Should eliminate 1 from (0,0) due to contradiction.
      expect(step.eliminations, isNotEmpty);
      final elim = step.eliminations.first;
      expect(elim.row, 0);
      expect(elim.col, 0);
      expect(elim.value, 1);
    });

    test('reports the cells of every branch, not just the pivot', () {
      // Captured from a generated puzzle. R1C3 is {1,7}:
      //   1 → row 1 loses 1, so in box 2 only R2C5 can hold 1.
      //   7 → R1C4 = 9 and (column 1) R9C1 = 7, so R8C1 = 4, so R2C1 = 9
      //       (the last 9 in column 1), so in row 2 only R2C5 can hold 1.
      // Regression: involvedCells used to be just the pivot and target.
      const solution =
          '157943826948612357236857194315728469672439518'
          '894561273589174632421396785763285941';
      final board = boardFromState(
        '050000826048002300200800100005000000070439510'
            '094000000500100000000306785003005901',
        '1379 17 79 147 1347 1679 5679 1567 579 79 36 679 567 37 4579 '
            '479 138 1238 267 2678 178 246 34679 234789 68 26 28 138 2567 '
            '125678 178 26 367 2378 68 679 4789 478 246 346 234 149 12 129 '
            '249 4678 268 27 2478 46',
      );

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expectConsistentWith(step!, solution);
      expect(step.placements, [const Placement(1, 4, 1)]);
      final cells = step.involvedCells;
      expect(cells.first, (row: 0, col: 2), reason: 'pivot first');
      expect(cells.last, (row: 1, col: 4), reason: 'target last');
      expect(cells.toSet(), {
        (row: 0, col: 2), // R1C3 pivot
        (row: 0, col: 3), // R1C4
        (row: 8, col: 0), // R9C1
        (row: 7, col: 0), // R8C1
        (row: 1, col: 0), // R2C1
        (row: 1, col: 4), // R2C5 target
      });
    });

    test('a contradiction reports the cells that clash', () {
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([1, 2]));
      board.getCell(0, 1).setCandidates(CandidateSet.of([1]));

      final step = strategy.apply(board)!;
      expect(step.eliminations, [const Elimination(0, 0, 1)]);
      expect(step.involvedCells.toSet(), {(row: 0, col: 0), (row: 0, col: 1)});
    });

    test('returns null when no forcing chain exists', () {
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([1, 2, 3, 4]));
      board.getCell(0, 1).setCandidates(CandidateSet.of([5, 6, 7, 8]));

      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
