import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

/// One puzzle as it appears in a printable PDF.
class PdfPuzzle {
  /// 1-based position of the puzzle in the document.
  final int number;
  final Puzzle puzzle;

  /// Payload encoded in the puzzle's QR code; see [puzzleQrPayload].
  final String qrData;

  /// 9x9 grid: 0 = given cell, 1+ = step number when that cell was solved.
  final List<List<int>> solveOrder;

  const PdfPuzzle({
    required this.number,
    required this.puzzle,
    required this.qrData,
    required this.solveOrder,
  });

  /// Wraps a generated [puzzle], deriving its QR payload and solve order.
  factory PdfPuzzle.fromPuzzle(Puzzle puzzle, {required int number}) =>
      PdfPuzzle(
        number: number,
        puzzle: puzzle,
        qrData: puzzleQrPayload(puzzle),
        solveOrder: solveOrderOf(puzzle),
      );

  /// The same puzzle at a different position in the document.
  PdfPuzzle renumbered(int number) => PdfPuzzle(
    number: number,
    puzzle: puzzle,
    qrData: qrData,
    solveOrder: solveOrder,
  );
}

/// The text encoded in a printed puzzle's QR code.
///
/// Format: `S`, the difficulty index (one digit), then the 81-character
/// row-major givens string with `0` for empty cells. Puzzles that have
/// already been printed carry this exact format, and the app's scanner
/// parses it, so it must never change.
String puzzleQrPayload(Puzzle puzzle) =>
    'S${puzzle.difficulty.index}${puzzle.initialBoard.toFlatString()}';

/// The order in which the solver fills each cell of [puzzle].
///
/// Uses the solve result cached at generation time when there is one.
List<List<int>> solveOrderOf(Puzzle puzzle) {
  final steps =
      puzzle.solveResult?.steps ?? Solver().solve(puzzle.initialBoard).steps;

  final order = List.generate(9, (_) => List.filled(9, 0));
  var stepNum = 0;
  for (final step in steps) {
    for (final p in step.placements) {
      stepNum++;
      order[p.row][p.col] = stepNum;
    }
  }
  return order;
}

/// How many times [generatePdfPuzzle] calls the generator before giving up.
const maxGenerateCalls = 10;

/// Generates one puzzle at [difficulty] ready for the PDF, retrying the
/// generator up to [maxGenerateCalls] times; throws [StateError] if it never
/// succeeds.
///
/// Pure and synchronous so callers can run it in an isolate (`Isolate.run`
/// in the CLI, `compute` in Flutter).
PdfPuzzle generatePdfPuzzle(
  Difficulty difficulty, {
  int number = 1,
  Random? random,
}) {
  final generator = PuzzleGenerator(random: random ?? Random());
  // Each call already makes many attempts and practically always succeeds;
  // the bound only keeps a regression from hanging the export forever.
  for (var call = 0; call < maxGenerateCalls; call++) {
    final puzzle = generator.generate(difficulty);
    if (puzzle != null) return PdfPuzzle.fromPuzzle(puzzle, number: number);
  }
  throw StateError('Could not generate a ${difficulty.label} puzzle');
}
