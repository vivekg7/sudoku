import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  final strategy = SimpleColoring();

  group('Simple Coloring', () {
    test('Rule 4: eliminates candidate that sees both colors', () {
      final board = Board.empty();

      // Build a conjugate chain for value 3.
      // Row 0: 3 at cols 0 and 8 only (conjugate pair).
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 5]));
      board.getCell(0, 8).setCandidates(CandidateSet.of([3, 7]));

      // Col 0: 3 at rows 0 and 6 only (conjugate pair).
      // Row 0 col 0 already set. Row 6 col 0:
      board.getCell(6, 0).setCandidates(CandidateSet.of([3, 9]));

      // Col 8: 3 at rows 0 and 6 only (conjugate pair).
      board.getCell(6, 8).setCandidates(CandidateSet.of([3, 4]));

      // Coloring: (0,0)=C0, (0,8)=C1, (6,0)=C1, (6,8)=C0
      // Cell (3,0) has candidate 3 - sees (0,0) in col 0 (C0)
      //   and sees (6,0) in col 0 (C1) → sees both colors → eliminate 3.
      board.getCell(3, 0).setCandidates(CandidateSet.of([3, 6]));

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.simpleColoring);
      expect(step.eliminations, isNotEmpty);

      final elim3_0 = step.eliminations.where(
        (e) => e.row == 3 && e.col == 0 && e.value == 3,
      );
      expect(elim3_0, isNotEmpty);
    });

    test('Rule 4: eliminates a cell that belongs to another chain', () {
      // Regression: cells coloured by an earlier chain were skipped, so a
      // cell in one chain was never checked against another chain.
      final board = Board.empty();
      void put(int r, int c) =>
          board.getCell(r, c).setCandidates(CandidateSet.of([3]));
      // Chain 2 (found first, in row 1): R1C2 = R1C5.
      put(0, 1);
      put(0, 4);
      // Chain 1: R2C4 = R2C9 = R6C9 = R6C5 (colours A, B, A, B).
      put(1, 3);
      put(1, 8);
      put(5, 8);
      put(5, 4);
      // Third 3s so column 5 and box 2 are not conjugate pairs.
      put(8, 4);
      put(2, 5);
      // R1C5 sees R2C4 (A, box 2) and R6C5 (B, column 5): not 3.

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.eliminations, [const Elimination(0, 4, 3)]);
      expect(step.involvedCells.toSet(), {
        (row: 1, col: 3),
        (row: 1, col: 8),
        (row: 5, col: 8),
        (row: 5, col: 4),
      });
    });

    test('Rule 2: color wrap eliminates every cell of the wrapped color', () {
      // Candidate 5. Conjugate pairs: row 1 {R1C1, R1C7}, column 7
      // {R1C7, R6C7}, row 6 {R6C7, R6C2}, column 2 {R6C2, R3C2}.
      // Colours: R1C1 A, R1C7 B, R6C7 A, R6C2 B, R3C2 A.
      // R1C1 and R3C2 are both A and share box 1, so A is false.
      // R2C3 makes box 1 hold three 5s, so it is not a conjugate pair.
      final board = Board.empty();
      void put(int r, int c) =>
          board.getCell(r, c).setCandidates(CandidateSet.of([5, 9]));
      put(0, 0);
      put(0, 6);
      put(5, 6);
      put(5, 1);
      put(2, 1);
      put(1, 2);

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.simpleColoring);
      expect(step.eliminations.toSet(), {
        const Elimination(0, 0, 5),
        const Elimination(5, 6, 5),
        const Elimination(2, 1, 5),
      });
      expect(step.description, contains('wrap'));
    });

    test('returns null when no conjugate pairs exist', () {
      final board = Board.empty();
      // No value with exactly 2 positions in any house.
      board.getCell(0, 0).setCandidates(CandidateSet.of([1, 2, 3]));
      board.getCell(0, 1).setCandidates(CandidateSet.of([1, 2, 4]));
      board.getCell(0, 2).setCandidates(CandidateSet.of([1, 5, 6]));

      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
