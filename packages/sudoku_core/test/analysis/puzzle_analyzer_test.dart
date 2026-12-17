import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

/// A puzzle whose cached solve path is [steps], graded as the solver would.
Puzzle _puzzleWithSteps(List<SolveStep> steps, {int givens = 30}) {
  final values = List.generate(81, (i) => i < givens ? 1 : 0);
  final board = Board.fromValues([
    for (var r = 0; r < 9; r++) values.sublist(r * 9, r * 9 + 9),
  ]);
  return Puzzle(
    initialBoard: board,
    solution: board.clone(),
    board: board.clone(),
    difficulty: Solver.classifyPuzzle(steps: steps),
    solveResult: SolveResult(
      steps: steps,
      difficulty: Solver.classifyPuzzle(steps: steps),
      isSolved: true,
    ),
  );
}

List<SolveStep> _path(List<StrategyType> advanced, {int singles = 40}) => [
  ...List.generate(
    singles,
    (_) => const SolveStep(strategy: StrategyType.hiddenSingle),
  ),
  for (final s in advanced) SolveStep(strategy: s),
];

void main() {
  group('PuzzleAnalyzer score', () {
    test('score always lands in the band of the puzzle\'s level', () {
      for (final level in Difficulty.values) {
        final strategies = StrategyType.ofTier(level);
        // Light and very heavy workloads both stay inside the band.
        for (final repeat in [1, 40]) {
          for (final givens in [17, 45]) {
            final puzzle = _puzzleWithSteps(
              _path([for (var i = 0; i < repeat; i++) strategies.last]),
              givens: givens,
            );
            final analysis = PuzzleAnalyzer.analyze(puzzle);
            final band = difficultyScoreBands[level]!;
            expect(analysis.difficulty, level);
            expect(
              analysis.scoreBreakdown.totalScore,
              inInclusiveRange(band.min, band.max),
              reason: '${level.label}, x$repeat, $givens givens',
            );
            expect(analysis.scoreBreakdown.hardestContribution, band.min);
          }
        }
      }
    });

    test('the shown components add up to the total, cap included', () {
      // A long Beginner solve overflows the narrow Beginner band.
      final capped = PuzzleAnalyzer.analyze(
        _puzzleWithSteps(_path([], singles: 60), givens: 21),
      ).scoreBreakdown;
      final light = PuzzleAnalyzer.analyze(
        _puzzleWithSteps(_path([StrategyType.xWing]), givens: 34),
      ).scoreBreakdown;
      expect(capped.levelCap, greaterThan(0));
      expect(light.levelCap, 0);
      for (final b in [capped, light]) {
        expect(
          b.hardestContribution +
              b.advancedContribution +
              b.givenPenalty +
              b.stepPenalty -
              b.levelCap,
          b.totalScore,
        );
      }
    });

    test('more work scores higher within the same level', () {
      final light = PuzzleAnalyzer.analyze(
        _puzzleWithSteps(_path([StrategyType.xWing]), givens: 34),
      );
      final heavy = PuzzleAnalyzer.analyze(
        _puzzleWithSteps(
          _path(List.filled(6, StrategyType.xWing), singles: 50),
          givens: 24,
        ),
      );
      expect(light.difficulty, Difficulty.medium);
      expect(heavy.difficulty, Difficulty.medium);
      expect(
        heavy.scoreBreakdown.totalScore,
        greaterThan(light.scoreBreakdown.totalScore),
      );
    });

    test('hardest strategy is ranked by weight', () {
      final analysis = PuzzleAnalyzer.analyze(
        _puzzleWithSteps(
          _path([StrategyType.forcingChain, StrategyType.almostLockedSet]),
        ),
      );
      expect(analysis.hardestStrategy, StrategyType.forcingChain);
    });

    test('generated puzzles score inside their level band', () {
      for (final level in Difficulty.values) {
        final puzzle = PuzzleGenerator(random: Random(3)).generate(level)!;
        final analysis = PuzzleAnalyzer.analyze(puzzle);
        final band = difficultyScoreBands[level]!;
        expect(analysis.difficulty, level);
        expect(
          analysis.scoreBreakdown.totalScore,
          inInclusiveRange(band.min, band.max),
        );
      }
    });
  });

  group('PuzzleAnalyzer bottlenecks', () {
    const single = SolveStep(
      strategy: StrategyType.hiddenSingle,
      placements: [Placement(0, 0, 1)],
    );

    test('credits the placement an advanced elimination unlocks', () {
      final steps = [
        single,
        const SolveStep(
          strategy: StrategyType.xWing,
          eliminations: [Elimination(4, 4, 7)],
        ),
        const SolveStep(
          strategy: StrategyType.pointingPair,
          eliminations: [Elimination(4, 5, 7)],
        ),
        const SolveStep(
          strategy: StrategyType.nakedSingle,
          placements: [Placement(4, 4, 3)],
        ),
        const SolveStep(
          strategy: StrategyType.hiddenSingle,
          placements: [Placement(5, 5, 2)],
        ),
      ];
      final analysis = PuzzleAnalyzer.analyze(_puzzleWithSteps(steps));

      expect(analysis.bottlenecks, hasLength(1));
      final b = analysis.bottlenecks.single;
      expect((b.row, b.col, b.value), (4, 4, 3));
      expect(b.strategy, StrategyType.xWing);
      expect(b.stepIndex, 1);
    });

    test('a hard placing step keeps its own credit', () {
      final steps = [
        single,
        const SolveStep(
          strategy: StrategyType.pointingPair,
          eliminations: [Elimination(4, 5, 7)],
        ),
        const SolveStep(
          strategy: StrategyType.forcingChain,
          placements: [Placement(4, 4, 3)],
        ),
      ];
      final analysis = PuzzleAnalyzer.analyze(_puzzleWithSteps(steps));

      expect(analysis.bottlenecks.single.strategy, StrategyType.forcingChain);
      expect(analysis.bottlenecks.single.stepIndex, 2);
    });

    test('singles-only puzzles have no bottlenecks', () {
      final analysis = PuzzleAnalyzer.analyze(
        _puzzleWithSteps(List.filled(40, single)),
      );
      expect(analysis.bottlenecks, isEmpty);
    });

    test('generated puzzles show their level-defining technique', () {
      for (final level in Difficulty.values.skip(1)) {
        final puzzle = PuzzleGenerator(random: Random(4)).generate(level)!;
        final analysis = PuzzleAnalyzer.analyze(puzzle);
        expect(
          analysis.bottlenecks.map((b) => b.strategy.tier),
          contains(level),
          reason: level.label,
        );
      }
    });
  });
}
