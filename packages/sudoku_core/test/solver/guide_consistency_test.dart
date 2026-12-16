import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

/// The strategy implementation that should find each walkthrough's pattern.
Strategy _strategyFor(StrategyType type) => switch (type) {
  StrategyType.nakedSingle => NakedSingle(),
  StrategyType.hiddenSingle => HiddenSingle(),
  StrategyType.nakedPair => NakedSubset(2),
  StrategyType.hiddenPair => HiddenSubset(2),
  StrategyType.nakedTriple => NakedSubset(3),
  StrategyType.hiddenTriple => HiddenSubset(3),
  StrategyType.nakedQuad => NakedSubset(4),
  StrategyType.hiddenQuad => HiddenSubset(4),
  StrategyType.pointingPair || StrategyType.pointingTriple => Pointing(),
  StrategyType.boxLineReduction => BoxLineReduction(),
  StrategyType.xWing => Fish(2),
  StrategyType.swordfish => Fish(3),
  StrategyType.jellyfish => Fish(4),
  StrategyType.xyWing => XYWing(),
  StrategyType.xyzWing => XYZWing(),
  StrategyType.uniqueRectangleType1 ||
  StrategyType.uniqueRectangleType2 ||
  StrategyType.uniqueRectangleType3 ||
  StrategyType.uniqueRectangleType4 => UniqueRectangle(),
  StrategyType.simpleColoring => SimpleColoring(),
  StrategyType.xChain => XChain(),
  StrategyType.xyChain => XYChain(),
  StrategyType.alternatingInferenceChain => AIC(),
  StrategyType.forcingChain => ForcingChain(),
  StrategyType.almostLockedSet => AlmostLockedSet(),
  StrategyType.sueDeCoq => SueDeCoq(),
  StrategyType.backtracking ||
  StrategyType.wrongValue ||
  StrategyType.wrongNote => throw ArgumentError('no guide for $type'),
};

/// Every strategy walkthrough must teach a deduction the solver itself
/// makes on the walkthrough's board, so the guide can't drift from the
/// strategy it explains.
void main() {
  for (final guide in allStrategyGuides) {
    // Forcing chains propagate across the whole grid, and a walkthrough
    // board only pencils in the cells it talks about - every other empty
    // cell has no candidates, which propagation rightly treats as a
    // contradiction. The walkthrough can't be replayed by the solver.
    final replayable = guide.strategy != StrategyType.forcingChain;

    test('${guide.strategy.label} walkthrough matches the solver', () {
      final board = Board.fromValues(guide.board);
      if (guide.candidates.every((c) => c.isEmpty)) {
        // Scanning walkthroughs (singles) show digits only.
        computeCandidates(board);
      } else {
        for (var i = 0; i < 81; i++) {
          final cell = board.getCell(i ~/ 9, i % 9);
          if (cell.isEmpty) {
            cell.setCandidates(CandidateSet.of(guide.candidates[i]));
          }
        }
      }
      expect(board.isValid, isTrue, reason: 'the board repeats a digit');

      final step = _strategyFor(guide.strategy).apply(board);
      expect(step, isNotNull, reason: 'the solver finds no pattern');
      expect(step!.strategy, guide.strategy);

      final taught = {
        for (final s in guide.steps)
          for (final (r, c, v) in s.eliminateCandidates) Elimination(r, c, v),
      };
      final placed = {
        for (final s in guide.steps)
          for (final (r, c, v) in s.placeCells) Placement(r, c, v),
      };
      expect(step.eliminations.toSet(), containsAll(taught));
      expect(step.placements.toSet(), containsAll(placed));
    }, skip: replayable ? false : 'needs a fully pencilled board');
  }
}
