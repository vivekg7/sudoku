import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:sudoku_pdf/sudoku_pdf.dart';

/// Generates printable Sudoku PDFs from the command line.
///
/// The page layout lives in `package:sudoku_pdf`, shared with the Flutter
/// app; this class only generates the puzzles and writes the file.
class CliPdfService {
  /// Generates [count] puzzles, lays them out and writes the PDF to
  /// [outputPath].
  ///
  /// Calls [onProgress] each time a puzzle finishes, with the number done.
  Future<void> generateAndSave(
    String outputPath, {
    required int count,
    required Difficulty difficulty,
    bool includeRoughGrid = false,
    bool includeHints = true,
    bool includeQuotes = true,
    void Function(int completed)? onProgress,
  }) async {
    final puzzles = await generatePuzzles(
      count,
      difficulty,
      onProgress: onProgress,
    );
    final bytes = await buildSudokuPdf(
      puzzles,
      includeRoughGrid: includeRoughGrid,
      includeHints: includeHints,
      includeQuotes: includeQuotes,
    );
    await File(outputPath).writeAsBytes(bytes, flush: true);
  }

  /// Generates [count] puzzles in parallel, one isolate per puzzle and at
  /// most one isolate per CPU core at a time.
  ///
  /// Puzzle generation is CPU-bound and Master puzzles can take seconds
  /// each, so running them side by side cuts the wait roughly by the core
  /// count.
  static Future<List<PdfPuzzle>> generatePuzzles(
    int count,
    Difficulty difficulty, {
    void Function(int completed)? onProgress,
    int? workers,
  }) async {
    final results = List<PdfPuzzle?>.filled(count, null);
    var next = 0;
    var completed = 0;

    Future<void> worker() async {
      while (next < count) {
        final index = next++;
        results[index] = await _generateInIsolate(difficulty, index + 1);
        onProgress?.call(++completed);
      }
    }

    final poolSize = min(count, workers ?? Platform.numberOfProcessors);
    await Future.wait([for (var i = 0; i < poolSize; i++) worker()]);
    return [for (final p in results) p!];
  }
}

/// Runs [generatePdfPuzzle] on a fresh isolate.
///
/// Kept top-level so the closure sent to the isolate captures only these two
/// sendable arguments, not the caller's progress callback or result list.
Future<PdfPuzzle> _generateInIsolate(Difficulty difficulty, int number) =>
    Isolate.run(() => generatePdfPuzzle(difficulty, number: number));
