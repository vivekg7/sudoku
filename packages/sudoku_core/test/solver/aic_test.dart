import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  final strategy = AIC();

  group('Alternating Inference Chain', () {
    test('finds elimination via AIC', () {
      final board = Board.empty();

      // AIC chain:
      //   (6,0)[5] --strong(col 0, conjugate pair)--> (0,0)[5]
      //              ... but AIC impl starts from strong link nodes.
      //
      // Setup: col 0 has conjugate pair for 5: (0,0) and (6,0).
      // (6,0) is bi-value {5,2}: strong link within cell → (6,0)[5] ↔ (6,0)[2].
      // (6,4) is bi-value {2,5}: weak link for 2 in row 6 from (6,0)[2] → (6,4)[2].
      // Then (6,4) strong internal link → (6,4)[5].
      //
      // AIC endpoints: (6,0)[5] and (6,4)[5] - same candidate.
      // (6,8) has candidate 5, sees both via row 6 → eliminate 5.

      board.getCell(0, 0).setCandidates(CandidateSet.of([5, 1]));
      board.getCell(6, 0).setCandidates(CandidateSet.of([5, 2])); // bi-value
      board.getCell(6, 4).setCandidates(CandidateSet.of([2, 5])); // bi-value
      board.getCell(6, 8).setCandidates(CandidateSet.of([5, 9])); // target

      // Extra cells with 5 in row 6 to prevent conjugate pair for 5 in row 6.
      // Actually (6,0), (6,4), (6,8) already have 5 → 3 cells → no conjugate pair. ✓

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.alternatingInferenceChain);
      expect(step.eliminations, isNotEmpty);

      final hasElim = step.eliminations.any(
        (e) => e.row == 6 && e.col == 8 && e.value == 5,
      );
      expect(hasElim, isTrue);
      expect(step.involvedCells.toSet(), {(row: 6, col: 0), (row: 6, col: 4)});
    });

    test('reports every cell on the chain, not just the ends', () {
      // Candidate 5: R2C4 = R8C4 (column 4) - R8C7 (row 8) = R9C9 (box 9).
      // R2C9 sees both ends. Regression: only the two ends were reported,
      // so the hint could not highlight the links in between.
      final board = Board.empty();
      void put(int r, int c, List<int> cands) =>
          board.getCell(r, c).setCandidates(CandidateSet.of(cands));
      put(1, 3, [2, 5, 8]);
      put(7, 3, [1, 5, 7]);
      put(7, 6, [3, 5, 9]);
      put(8, 8, [4, 5, 6]);
      put(7, 1, [5, 6, 8]); // row 8 holds a third 5
      put(1, 0, [1, 4, 5]); // row 2 holds a third 5
      put(4, 8, [2, 5, 7]); // column 9 holds a third 5
      put(1, 8, [5, 6, 9]); // target

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.eliminations, [const Elimination(1, 8, 5)]);
      final chain = step.involvedCells;
      const expected = [
        (row: 1, col: 3),
        (row: 7, col: 3),
        (row: 7, col: 6),
        (row: 8, col: 8),
      ];
      expect(chain, anyOf([equals(expected), equals(expected.reversed)]));
    });

    test('returns null on empty board', () {
      final board = Board.empty();
      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
