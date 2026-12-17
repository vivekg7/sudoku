import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  group('PracticeGenerator.search', () {
    // One strategy per level, each common at its level, so a fixed seed
    // finds one within the default budget.
    for (final strategy in [
      StrategyType.hiddenSingle,
      StrategyType.nakedSingle,
      StrategyType.nakedPair,
      StrategyType.xWing,
      StrategyType.xyWing,
      StrategyType.simpleColoring,
      StrategyType.almostLockedSet,
    ]) {
      test('finds a ${strategy.tier.label} puzzle that needs '
          '${strategy.label}', () {
        final generator = PracticeGenerator(random: Random(3));
        PracticeSearch result;
        var calls = 0;
        do {
          result = generator.search(strategy);
          calls++;
        } while (result.puzzle == null && calls < 20);

        final puzzle = result.puzzle;
        expect(puzzle, isNotNull, reason: 'none found in $calls searches');
        expect(puzzle!.difficulty, strategy.tier);
        expect(puzzle.practiceStrategy, strategy);
        expect(PracticeGenerator.uses(puzzle, strategy), isTrue);
        expect(puzzle.solution.isSolved, isTrue);
        expect(result.tried, greaterThan(0));
      });
    }

    test('Beginner practice digs below the normal Beginner floor', () {
      final generator = PracticeGenerator(random: Random(5));
      final puzzle = generator.search(StrategyType.nakedSingle).puzzle!;
      var givens = 0;
      for (var i = 0; i < 81; i++) {
        if (puzzle.initialBoard.getCell(i ~/ 9, i % 9).isGiven) givens++;
      }
      expect(givens, greaterThanOrEqualTo(PracticeGenerator.beginnerMinGivens));
      expect(
        givens,
        lessThan(PuzzleGenerator.defaultMinGivens[Difficulty.beginner]!),
      );
    });

    test('refuses strategies that are not logical techniques', () {
      expect(PracticeGenerator.canPractice(StrategyType.backtracking), isFalse);
      expect(PracticeGenerator.canPractice(StrategyType.wrongValue), isFalse);
      expect(
        () => PracticeGenerator().search(StrategyType.backtracking),
        throwsArgumentError,
      );
    });
  });

  group('bundled practice puzzles', () {
    test('cover exactly the bundled strategies', () {
      expect(
        bundledPracticePuzzles.keys.toSet(),
        PracticeGenerator.bundledStrategies,
      );
    });

    // Guards the shipped data against solver changes: a bundled puzzle that
    // no longer needs its strategy at its level must be found again with
    // tool/find_practice_puzzles.dart.
    for (final MapEntry(key: strategy, value: puzzles)
        in bundledPracticePuzzles.entries) {
      test('every ${strategy.label} puzzle is unique, at its level and needs '
          'it', () {
        expect(puzzles, isNotEmpty);
        expect(puzzles.toSet(), hasLength(puzzles.length));
        for (final givens in puzzles) {
          final board = Board.fromString(givens);
          computeCandidates(board);
          expect(Backtracking.countSolutions(board, limit: 2), 1);

          final puzzle = PracticeGenerator.puzzleFromGivens(
            givens,
            strategy.tier,
          );
          expect(puzzle, isNotNull, reason: givens);
          expect(PracticeGenerator.uses(puzzle!, strategy), isTrue);
        }
      });
    }

    test('search picks a bundled puzzle, avoiding excluded ones', () {
      final strategy = StrategyType.jellyfish;
      final all = bundledPracticePuzzles[strategy]!;
      final keep = all.first;
      final exclude = all.skip(1).toSet();
      final generator = PracticeGenerator(random: Random(1));
      for (var i = 0; i < 5; i++) {
        final puzzle = generator.search(strategy, exclude: exclude).puzzle!;
        expect(puzzle.initialBoard.toFlatString(), keep);
        expect(puzzle.practiceStrategy, strategy);
      }
      // With every puzzle excluded it still plays one rather than none.
      final any = generator.search(strategy, exclude: all.toSet()).puzzle;
      expect(all, contains(any!.initialBoard.toFlatString()));
    });
  });

  group('PuzzleGenerator.minGivens', () {
    test('overrides only the levels it names', () {
      final generator = PuzzleGenerator(
        minGivens: const {Difficulty.beginner: 30},
      );
      expect(generator.minGivens[Difficulty.beginner], 30);
      expect(
        generator.minGivens[Difficulty.easy],
        PuzzleGenerator.defaultMinGivens[Difficulty.easy],
      );
    });
  });
}
