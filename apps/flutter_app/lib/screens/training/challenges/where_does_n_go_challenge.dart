import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

import '../../../services/training_storage_service.dart';
import 'challenge_support.dart';

/// A single "Where Does N Go?" challenge: a board where [targetDigit] is a
/// hidden single at ([targetRow], [targetCol]).
class WhereDoesNGoChallenge {
  /// The 9x9 board values (0 = empty).
  final List<List<int>> boardValues;

  /// Which cells are givens (part of the original puzzle).
  final List<List<bool>> isGiven;

  /// The digit the player must place.
  final int targetDigit;

  final int targetRow;
  final int targetCol;

  /// A house in which [targetDigit] fits only the target cell.
  final HouseType houseType;
  final int houseIndex;

  const WhereDoesNGoChallenge({
    required this.boardValues,
    required this.isGiven,
    required this.targetDigit,
    required this.targetRow,
    required this.targetCol,
    required this.houseType,
    required this.houseIndex,
  });
}

/// What to generate: the mode, the previous round's digit (never asked twice
/// in a row; 0 for none) and an optional seed for repeatable tests.
typedef WhereDoesNGoRequest = ({
  WhereDoesNGoMode mode,
  int lastDigit,
  int? seed,
});

/// Generates a challenge from Beginner/Easy puzzles by walking the solve
/// path to a hidden single. In Sprint mode, which names no house, the digit
/// must have no other single placement on the board so the answer is
/// unambiguous. Gives up (null) after [maxPuzzles] puzzles.
WhereDoesNGoChallenge? generateWhereDoesNGoChallenge(
  WhereDoesNGoRequest request, {
  int maxPuzzles = 40,
}) {
  final random = Random(request.seed);
  final generator = PuzzleGenerator(random: random);
  final solver = Solver();

  for (var attempt = 0; attempt < maxPuzzles; attempt++) {
    final puzzle = generator.generate(
      random.nextBool() ? Difficulty.beginner : Difficulty.easy,
    );
    if (puzzle == null) continue;
    final result = solver.solve(puzzle.initialBoard);

    // Replay the solve path on a fresh board until a usable hidden single.
    final board = puzzle.initialBoard.clone();
    computeCandidates(board);
    for (final step in result.steps) {
      if (step.strategy == StrategyType.hiddenSingle &&
          step.placements.isNotEmpty) {
        final p = step.placements.first;
        final usable =
            p.value != request.lastDigit &&
            !(request.mode == WhereDoesNGoMode.sprint &&
                hasOtherSinglePlacement(board, p.value, p.row, p.col));
        final house = usable
            ? hiddenSingleHouse(board, p.value, p.row, p.col)
            : null;
        if (house != null) {
          return WhereDoesNGoChallenge(
            boardValues: snapshotValues(board),
            isGiven: snapshotGivens(board),
            targetDigit: p.value,
            targetRow: p.row,
            targetCol: p.col,
            houseType: house.type,
            houseIndex: house.index,
          );
        }
      }
      applyStep(board, step);
    }
  }
  return null;
}

/// The house in which [digit] can only go at ([row], [col]) on [board], or
/// null if there is none.
///
/// Read from the board's candidates rather than the solver's description
/// text. When several houses qualify, picks the one the solver scans first
/// (row i, column i, box i, then i + 1), so the prompt matches the solver's
/// own hint.
({HouseType type, int index})? hiddenSingleHouse(
  Board board,
  int digit,
  int row,
  int col,
) {
  if (!board.getCell(row, col).candidates.contains(digit)) return null;
  final box = (row ~/ 3) * 3 + col ~/ 3;
  final houses =
      [
        (type: HouseType.row, index: row),
        (type: HouseType.column, index: col),
        (type: HouseType.box, index: box),
      ]..sort(
        (a, b) => a.index != b.index
            ? a.index.compareTo(b.index)
            : a.type.scanOrder.compareTo(b.type.scanOrder),
      );
  for (final house in houses) {
    final onlyHere = houseCells(house.type, house.index).every((pos) {
      final (r, c) = pos;
      if (r == row && c == col) return true;
      final cell = board.getCell(r, c);
      return cell.value != digit &&
          !(cell.isEmpty && cell.candidates.contains(digit));
    });
    if (onlyHere) return house;
  }
  return null;
}

/// Whether [digit] has a naked or hidden single anywhere on [board] other
/// than ([skipRow], [skipCol]).
bool hasOtherSinglePlacement(Board board, int digit, int skipRow, int skipCol) {
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      if (r == skipRow && c == skipCol) continue;
      final cell = board.getCell(r, c);
      if (cell.isFilled || !cell.candidates.contains(digit)) continue;
      if (cell.candidates.length == 1) return true;
      if (hiddenSingleHouse(board, digit, r, c) != null) return true;
    }
  }
  return false;
}

extension on HouseType {
  /// Order within one index of the solver's hidden-single scan.
  int get scanOrder => switch (this) {
    HouseType.row => 0,
    HouseType.column => 1,
    HouseType.box => 2,
  };
}
