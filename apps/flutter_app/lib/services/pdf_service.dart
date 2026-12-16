import 'package:flutter/foundation.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:sudoku_pdf/sudoku_pdf.dart';

/// Generates printable Sudoku PDFs.
///
/// The page layout lives in `package:sudoku_pdf`, shared with the CLI; this
/// class only generates the puzzles off the UI isolate.
class PdfService {
  /// Generates [count] puzzles at [difficulty] and returns the PDF bytes.
  ///
  /// [onProgress] is called each time a puzzle finishes generating, with the
  /// number of completed puzzles so far.
  Future<Uint8List> generatePdf(
    int count,
    Difficulty difficulty, {
    bool includeRoughGrid = false,
    bool includeHints = true,
    bool includeQuotes = true,
    void Function(int completed)? onProgress,
  }) async {
    final puzzles = await _generatePuzzlesParallel(
      count,
      difficulty,
      onProgress,
    );
    return buildSudokuPdf(
      puzzles,
      includeRoughGrid: includeRoughGrid,
      includeHints: includeHints,
      includeQuotes: includeQuotes,
    );
  }

  /// Generates each puzzle in its own isolate so they run concurrently.
  ///
  /// `compute` rather than `Isolate.run` so this still works (sequentially)
  /// on the web.
  static Future<List<PdfPuzzle>> _generatePuzzlesParallel(
    int count,
    Difficulty difficulty,
    void Function(int completed)? onProgress,
  ) async {
    var completed = 0;
    return Future.wait([
      for (var i = 0; i < count; i++)
        compute(_generatePuzzle, (difficulty, i + 1)).then((puzzle) {
          onProgress?.call(++completed);
          return puzzle;
        }),
    ]);
  }

  static PdfPuzzle _generatePuzzle((Difficulty, int) params) =>
      generatePdfPuzzle(params.$1, number: params.$2);
}
