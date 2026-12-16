import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

import 'puzzle_states.dart';
import 'strategy_test_helper.dart';

/// Brute force: is there any pivot {X,Y}, pincers {X,Z} and {Y,Z} seeing
/// the pivot, and a cell seeing both pincers that still has Z?
bool _xyWingExists(Board board) {
  final bi = [
    for (var i = 0; i < 81; i++)
      if (board.getCell(i ~/ 9, i % 9).isEmpty &&
          board.getCell(i ~/ 9, i % 9).candidates.length == 2)
        board.getCell(i ~/ 9, i % 9),
  ];
  bool sees(Cell a, Cell b) => isPeer(a.row, a.col, b.row, b.col);
  for (final pivot in bi) {
    final [x, y] = pivot.candidates.toList();
    for (final a in bi) {
      for (final b in bi) {
        if (!sees(pivot, a) || !sees(pivot, b) || a == b) continue;
        if (!a.candidates.contains(x) || a.candidates.contains(y)) continue;
        if (!b.candidates.contains(y) || b.candidates.contains(x)) continue;
        final z = a.candidates.firstWhere((v) => v != x);
        if (!b.candidates.contains(z)) continue;
        for (var i = 0; i < 81; i++) {
          final t = board.getCell(i ~/ 9, i % 9);
          if (t == a || t == b || t.isFilled) continue;
          if (t.candidates.contains(z) && sees(t, a) && sees(t, b)) {
            return true;
          }
        }
      }
    }
  }
  return false;
}

void main() {
  group('XY-Wing', () {
    final strategy = XYWing();

    test('finds XY-Wing and eliminates Z from common peers', () {
      final board = Board.empty();

      // Pivot at R1C1 (0,0) with {3, 5}.
      // Pincer 1 at R1C5 (0,4) with {3, 7} - shares row with pivot.
      // Pincer 2 at R4C1 (3,0) with {5, 7} - shares column with pivot.
      // Z = 7.
      // Common peer of both pincers: R4C5 (3,4) - shares row with pincer2
      // and column with pincer1.
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 5]));
      board.getCell(0, 4).setCandidates(CandidateSet.of([3, 7]));
      board.getCell(3, 0).setCandidates(CandidateSet.of([5, 7]));
      board
          .getCell(3, 4)
          .setCandidates(CandidateSet.of([7, 8, 9])); // should eliminate 7

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.xyWing);
      expect(step.eliminations, isNotEmpty);

      final elim = step.eliminations.where(
        (e) => e.row == 3 && e.col == 4 && e.value == 7,
      );
      expect(elim, isNotEmpty);
    });

    test('finds the wing when the {Y,Z} pincer precedes {X,Z}', () {
      // Regression: pincers were paired as (i, j > i) over the pivot's
      // peer list, so a wing whose {Y,Z} pincer is listed first (row
      // peers come before column peers) was never found.
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 5])); // X=3,Y=5
      board.getCell(0, 4).setCandidates(CandidateSet.of([5, 7])); // row
      board.getCell(3, 0).setCandidates(CandidateSet.of([3, 7])); // column
      board.getCell(3, 4).setCandidates(CandidateSet.of([7, 8, 9]));

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.eliminations, [const Elimination(3, 4, 7)]);
    });

    test('finds every XY-Wing a brute-force search finds', () {
      var available = 0;
      forEachSolveState(12, 3, (state, solution) {
        if (!_xyWingExists(state)) return;
        available++;
        final step = strategy.apply(state);
        expect(step, isNotNull, reason: 'missed XY-Wing in\n$state');
        expectConsistentWith(step!, solution);
      });
      // Guard against the property passing vacuously.
      expect(available, greaterThan(0));
    });

    test('returns null when no XY-Wing exists', () {
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([3, 5]));
      board.getCell(0, 4).setCandidates(CandidateSet.of([3, 7]));
      // No matching second pincer.

      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
