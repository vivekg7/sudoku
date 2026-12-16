import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

import '../../../services/training_storage_service.dart';
import 'challenge_support.dart';

/// Data for a single Candidate Fill challenge.
class CandidateFillChallenge {
  /// The 9x9 board values (0 = empty).
  final List<List<int>> boardValues;

  /// Which cells are givens.
  final List<List<bool>> isGiven;

  /// The target house.
  final HouseType houseType;
  final int houseIndex;

  /// Every cell of the target house.
  final Set<(int, int)> regionCells;

  /// The target house's empty cells — the ones the player fills.
  final Set<(int, int)> emptyCells;

  /// Correct candidates for each empty cell: (row, col) → {digits}.
  final Map<(int, int), Set<int>> correctCandidates;

  const CandidateFillChallenge({
    required this.boardValues,
    required this.isGiven,
    required this.houseType,
    required this.houseIndex,
    required this.regionCells,
    required this.emptyCells,
    required this.correctCandidates,
  });
}

/// What to generate: the mode, the previous round's house (never repeated
/// back to back) and an optional seed for repeatable tests.
typedef CandidateFillRequest = ({
  CandidateFillMode mode,
  HouseType? lastHouseType,
  int? lastHouseIndex,
  int? seed,
});

/// Generates a challenge: a Beginner/Easy puzzle advanced part-way along its
/// solve path (further in easier modes, so fewer cells are empty), then a
/// house of the mode's type with the mode's number of empty cells, each
/// having at least two candidates. Gives up (null) after [maxPuzzles].
CandidateFillChallenge? generateCandidateFillChallenge(
  CandidateFillRequest request, {
  int maxPuzzles = 40,
}) {
  final mode = request.mode;
  final random = Random(request.seed);
  final generator = PuzzleGenerator(random: random);
  final solver = Solver();

  for (var attempt = 0; attempt < maxPuzzles; attempt++) {
    final puzzle = generator.generate(
      random.nextBool() ? Difficulty.beginner : Difficulty.easy,
    );
    if (puzzle == null) continue;
    final result = solver.solve(puzzle.initialBoard);

    final board = puzzle.initialBoard.clone();
    computeCandidates(board);
    final fraction = switch (mode) {
      CandidateFillMode.chill => 0.6,
      CandidateFillMode.quick => 0.4,
      CandidateFillMode.sprint => 0.2,
    };
    final stepsToApply = (result.steps.length * fraction).round();
    for (var i = 0; i < stepsToApply && i < result.steps.length; i++) {
      applyStep(board, result.steps[i]);
    }

    final values = snapshotValues(board);
    final houseType = mode.houseTypes[random.nextInt(mode.houseTypes.length)];
    final indices = List.generate(9, (i) => i)..shuffle(random);
    for (final houseIndex in indices) {
      if (houseType == request.lastHouseType &&
          houseIndex == request.lastHouseIndex) {
        continue;
      }
      final regionCells = houseCells(houseType, houseIndex);
      final emptyCells = {
        for (final (r, c) in regionCells)
          if (board.getCell(r, c).isEmpty) (r, c),
      };
      if (emptyCells.length < mode.minEmptyCells ||
          emptyCells.length > mode.maxEmptyCells) {
        continue;
      }
      final correct = {
        for (final (r, c) in emptyCells)
          (r, c): candidatesFromValues(values, r, c),
      };
      if (correct.values.any((digits) => digits.length < 2)) continue;

      return CandidateFillChallenge(
        boardValues: values,
        isGiven: snapshotGivens(board),
        houseType: houseType,
        houseIndex: houseIndex,
        regionCells: regionCells,
        emptyCells: emptyCells,
        correctCandidates: correct,
      );
    }
  }
  return null;
}

/// The digits not yet used in the row, column or box of ([row], [col]).
Set<int> candidatesFromValues(List<List<int>> values, int row, int col) {
  final candidates = {1, 2, 3, 4, 5, 6, 7, 8, 9};
  for (var i = 0; i < 9; i++) {
    candidates.remove(values[row][i]);
    candidates.remove(values[i][col]);
  }
  final boxRow = (row ~/ 3) * 3;
  final boxCol = (col ~/ 3) * 3;
  for (var r = boxRow; r < boxRow + 3; r++) {
    for (var c = boxCol; c < boxCol + 3; c++) {
      candidates.remove(values[r][c]);
    }
  }
  return candidates;
}

/// One difference between the player's candidates and the correct ones.
class CandidateError {
  final int row;
  final int col;
  final int digit;

  /// True for a candidate the player left out; false for one they added
  /// that can't go there (a "phantom").
  final bool isMissed;

  final String reason;

  const CandidateError({
    required this.row,
    required this.col,
    required this.digit,
    required this.isMissed,
    required this.reason,
  });
}

/// Every missed and phantom candidate in [player]'s answer, with the reason.
List<CandidateError> candidateErrors(
  CandidateFillChallenge challenge,
  Map<(int, int), Set<int>> player,
) {
  final errors = <CandidateError>[];
  for (final cell in challenge.emptyCells) {
    final (row, col) = cell;
    final correct = challenge.correctCandidates[cell]!;
    final marked = player[cell] ?? const <int>{};
    final at = 'R${row + 1}C${col + 1}';
    for (final digit in correct.difference(marked)) {
      errors.add(
        CandidateError(
          row: row,
          col: col,
          digit: digit,
          isMissed: true,
          reason:
              'You missed $digit in $at — no $digit in row ${row + 1}, '
              'column ${col + 1}, or box ${(row ~/ 3) * 3 + col ~/ 3 + 1}.',
        ),
      );
    }
    for (final digit in marked.difference(correct)) {
      errors.add(
        CandidateError(
          row: row,
          col: col,
          digit: digit,
          isMissed: false,
          reason: _phantomReason(challenge.boardValues, digit, row, col),
        ),
      );
    }
  }
  return errors;
}

String _phantomReason(List<List<int>> board, int digit, int row, int col) {
  final at = 'R${row + 1}C${col + 1}';
  if (board[row].contains(digit)) {
    return '$digit can\'t go in $at — $digit is already in row ${row + 1}.';
  }
  if ([for (var r = 0; r < 9; r++) board[r][col]].contains(digit)) {
    return '$digit can\'t go in $at — $digit is already in column '
        '${col + 1}.';
  }
  final box = (row ~/ 3) * 3 + col ~/ 3;
  if (houseCells(HouseType.box, box).any((p) => board[p.$1][p.$2] == digit)) {
    return '$digit can\'t go in $at — $digit is already in box ${box + 1}.';
  }
  return '$digit is not a valid candidate for $at.';
}

/// Tally of the player's candidates against the correct ones.
({int total, int correct, int missed, int phantom}) candidateSummary(
  CandidateFillChallenge challenge,
  Map<(int, int), Set<int>> player,
) {
  var total = 0, correct = 0, missed = 0, phantom = 0;
  for (final cell in challenge.emptyCells) {
    final right = challenge.correctCandidates[cell]!;
    final marked = player[cell] ?? const <int>{};
    total += right.length;
    correct += right.intersection(marked).length;
    missed += right.difference(marked).length;
    phantom += marked.difference(right).length;
  }
  return (total: total, correct: correct, missed: missed, phantom: phantom);
}
