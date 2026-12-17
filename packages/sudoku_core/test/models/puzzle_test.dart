import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

const _solvedFlat =
    '534678912672195348198342567859761423426853791713924856961537284287419635345286179';

const _puzzleFlat =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

void main() {
  group('Puzzle', () {
    late Puzzle puzzle;

    setUp(() {
      puzzle = Puzzle(
        initialBoard: Board.fromString(_puzzleFlat),
        solution: Board.fromString(_solvedFlat),
        board: Board.fromString(_puzzleFlat),
        difficulty: Difficulty.medium,
      );
    });

    test('isSolved is false on unsolved board', () {
      expect(puzzle.isSolved, false);
    });

    test('isSolved is true when board matches solution', () {
      final solved = Puzzle(
        initialBoard: Board.fromString(_puzzleFlat),
        solution: Board.fromString(_solvedFlat),
        board: Board.fromString(_solvedFlat),
        difficulty: Difficulty.medium,
      );
      expect(solved.isSolved, true);
    });

    test('copy shares no mutable state', () {
      puzzle.board.getCell(0, 2).setValue(4);
      puzzle.history.push(
        Move(row: 0, col: 2, type: MoveType.setValue, newValue: 4),
      );
      final copy = puzzle.copy();

      copy.board.getCell(0, 3).setValue(6);
      copy.history.undo();

      expect(copy.board.getCell(0, 2).value, 4);
      expect(puzzle.board.getCell(0, 3).value, 0);
      expect(puzzle.history.canUndo, isTrue);
      expect(copy.difficulty, puzzle.difficulty);
      expect(copy.createdAt, puzzle.createdAt);
    });

    test('restarted returns to the initial board', () {
      puzzle.board.getCell(0, 2).setValue(4);
      puzzle.completionType = CompletionType.analyzed;
      final fresh = puzzle.restarted();

      expect(fresh.board.toFlatString(), _puzzleFlat);
      expect(fresh.board.getCell(0, 0).isGiven, isTrue);
      expect(fresh.completionType, isNull);
      expect(fresh.history.canUndo, isFalse);
    });

    test('copy keeps color marks; restarted clears them', () {
      final puzzle = Puzzle(
        initialBoard: Board.empty(),
        solution: Board.empty(),
        board: Board.empty(),
        difficulty: Difficulty.hard,
        practiceStrategy: StrategyType.xyWing,
      );
      puzzle.cellColors[10] = 2;
      expect(puzzle.colorAt(1, 1), 2);
      expect(puzzle.hasColors, isTrue);

      final copy = puzzle.copy();
      expect(copy.colorAt(1, 1), 2);
      copy.cellColors[10] = 5;
      expect(puzzle.colorAt(1, 1), 2, reason: 'copy must not share colors');

      final fresh = puzzle.restarted();
      expect(fresh.hasColors, isFalse);
      expect(fresh.practiceStrategy, StrategyType.xyWing);
    });

    test('emptyCellCount counts unfilled cells', () {
      expect(puzzle.emptyCellCount, greaterThan(0));
    });

    test('totalToFill counts non-given cells', () {
      expect(puzzle.totalToFill, greaterThan(0));
      expect(puzzle.totalToFill, puzzle.emptyCellCount);
    });

    test('has default history and createdAt', () {
      expect(puzzle.history.canUndo, false);
      expect(puzzle.createdAt, isNotNull);
    });
  });

  group('Difficulty', () {
    test('has 6 levels', () {
      expect(Difficulty.values.length, 6);
    });

    test('label capitalises name', () {
      expect(Difficulty.beginner.label, 'Beginner');
      expect(Difficulty.master.label, 'Master');
    });

    test('ordering is correct', () {
      expect(Difficulty.beginner.index < Difficulty.master.index, true);
    });
  });
}
