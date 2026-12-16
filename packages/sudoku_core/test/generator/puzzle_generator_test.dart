import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  group('PuzzleGenerator', () {
    late PuzzleGenerator generator;

    setUp(() {
      // Fixed seed for reproducible tests.
      generator = PuzzleGenerator(random: Random(42));
    });

    test('generates a valid beginner puzzle', () {
      final puzzle = generator.generate(Difficulty.beginner);

      expect(puzzle, isNotNull);
      expect(puzzle!.difficulty, Difficulty.beginner);
      expect(puzzle.solution.isSolved, isTrue);
      expect(puzzle.initialBoard.isValid, isTrue);
      expect(puzzle.board.isValid, isTrue);
    });

    test('generates a valid easy puzzle', () {
      final puzzle = generator.generate(Difficulty.easy);

      expect(puzzle, isNotNull);
      expect(puzzle!.difficulty, Difficulty.easy);
      expect(puzzle.solution.isSolved, isTrue);
    });

    test('generated puzzle has a unique solution', () {
      final puzzle = generator.generate(Difficulty.beginner);
      expect(puzzle, isNotNull);

      final testBoard = puzzle!.initialBoard.clone();
      computeCandidates(testBoard);
      final solutions = Backtracking.countSolutions(testBoard, limit: 2);

      expect(solutions, equals(1));
    });

    test('generated puzzle solution matches solver result', () {
      final puzzle = generator.generate(Difficulty.beginner);
      expect(puzzle, isNotNull);

      final solver = Solver();
      final result = solver.solve(puzzle!.initialBoard);

      expect(result.isSolved, isTrue);
    });

    test('initial board has givens marked correctly', () {
      final puzzle = generator.generate(Difficulty.beginner);
      expect(puzzle, isNotNull);

      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          final cell = puzzle!.initialBoard.getCell(r, c);
          if (cell.isFilled) {
            expect(
              cell.isGiven,
              isTrue,
              reason: 'Filled cell at ($r,$c) should be a given',
            );
          }
        }
      }
    });

    test('puzzle board starts as a copy of initial board', () {
      final puzzle = generator.generate(Difficulty.beginner);
      expect(puzzle, isNotNull);

      expect(
        puzzle!.board.toFlatString(),
        equals(puzzle.initialBoard.toFlatString()),
      );
    });

    test('puzzle has rotational symmetry in givens', () {
      final puzzle = generator.generate(Difficulty.beginner);
      expect(puzzle, isNotNull);

      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          final cell = puzzle!.initialBoard.getCell(r, c);
          final mirror = puzzle.initialBoard.getCell(8 - r, 8 - c);
          expect(
            cell.isFilled,
            equals(mirror.isFilled),
            reason:
                'Symmetry broken: ($r,$c) is ${cell.isFilled ? "filled" : "empty"} '
                'but (${8 - r},${8 - c}) is ${mirror.isFilled ? "filled" : "empty"}',
          );
        }
      }
    });

    test('generateBatch returns requested number of puzzles', () {
      final puzzles = generator.generateBatch(3, Difficulty.beginner);

      expect(puzzles.length, equals(3));
      for (final puzzle in puzzles) {
        expect(puzzle.difficulty, Difficulty.beginner);
        expect(puzzle.solution.isSolved, isTrue);
      }
    });

    test('different seeds produce different puzzles', () {
      final gen1 = PuzzleGenerator(random: Random(1));
      final gen2 = PuzzleGenerator(random: Random(2));

      final p1 = gen1.generate(Difficulty.beginner);
      final p2 = gen2.generate(Difficulty.beginner);

      expect(p1, isNotNull);
      expect(p2, isNotNull);
      // Extremely unlikely to be identical with different seeds.
      expect(
        p1!.solution.toFlatString(),
        isNot(equals(p2!.solution.toFlatString())),
      );
    });

    test('beginner puzzle has 40-50 givens', () {
      final puzzle = generator.generate(Difficulty.beginner);
      expect(puzzle, isNotNull);

      final givenCount = _countGivens(puzzle!);
      expect(givenCount, greaterThanOrEqualTo(40));
      expect(givenCount, lessThanOrEqualTo(50));
    });

    test('easy puzzle has fewer givens than beginner', () {
      final beginner = generator.generate(Difficulty.beginner);
      final easy = generator.generate(Difficulty.easy);
      expect(beginner, isNotNull);
      expect(easy, isNotNull);

      expect(_countGivens(easy!), lessThanOrEqualTo(40));
    });
  });

  group('PuzzleGenerator grading', () {
    // A small sample per level: the level must be exactly the tier of the
    // hardest strategy the puzzle needs, as the Difficulty Reference says.
    for (final level in Difficulty.values) {
      test('${level.label} puzzles need exactly ${level.label}-tier logic', () {
        for (final seed in [1, 2]) {
          final puzzle = PuzzleGenerator(random: Random(seed)).generate(level);
          expect(puzzle, isNotNull, reason: 'seed $seed');
          expect(puzzle!.difficulty, level);

          // Re-solve from scratch rather than trusting the cached result.
          final result = Solver().solve(
            puzzle.initialBoard,
            useBacktracking: false,
          );
          expect(result.isSolved, isTrue, reason: 'solvable by logic alone');
          expect(result.difficulty, level, reason: 'seed $seed');
          expect(result.hardestStrategy?.tier ?? Difficulty.beginner, level);
          expect(
            result.steps.map((s) => s.strategy),
            isNot(contains(StrategyType.backtracking)),
          );

          // The cached solve path is the same one, and it reaches the
          // stored solution.
          expect(puzzle.solveResult!.difficulty, level);
          final replay = puzzle.initialBoard.clone();
          computeCandidates(replay);
          for (final step in puzzle.solveResult!.steps) {
            Solver().applyStep(replay, step);
          }
          expect(replay.toFlatString(), puzzle.solution.toFlatString());

          final unique = puzzle.initialBoard.clone();
          computeCandidates(unique);
          expect(Backtracking.countSolutions(unique, limit: 2), 1);
        }
      });
    }
  });

  group('PuzzleGenerator bounds', () {
    test('generate gives up after maxAttempts instead of looping', () {
      // One attempt is rarely enough for Master; either outcome is fine,
      // but it must return promptly.
      final generator = PuzzleGenerator(random: Random(7), maxAttempts: 1);
      final puzzle = generator.generate(Difficulty.master);
      if (puzzle != null) expect(puzzle.difficulty, Difficulty.master);
    });

    test('generateBatch stops instead of looping forever', () {
      final generator = PuzzleGenerator(random: Random(7), maxAttempts: 1);
      final puzzles = generator.generateBatch(5, Difficulty.medium);
      expect(puzzles.length, lessThanOrEqualTo(5));
      for (final p in puzzles) {
        expect(p.difficulty, Difficulty.medium);
      }
    });

    test('the default budget reliably reaches the rarest level', () {
      // Medium is the least frequent hardest tier among random puzzles.
      for (var seed = 100; seed < 106; seed++) {
        final puzzle = PuzzleGenerator(random: Random(seed))
            .generate(Difficulty.medium);
        expect(puzzle, isNotNull, reason: 'seed $seed');
      }
    });
  });
}

int _countGivens(Puzzle puzzle) {
  var count = 0;
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      if (puzzle.initialBoard.getCell(r, c).isFilled) count++;
    }
  }
  return count;
}
