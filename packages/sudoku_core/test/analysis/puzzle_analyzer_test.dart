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
}
