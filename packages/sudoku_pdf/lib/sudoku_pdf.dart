/// Printable Sudoku PDFs: puzzle pages with QR codes, optional rough-work
/// grids and solve-order hint pages.
///
/// Shared by the Flutter app and the CLI so a printed puzzle looks, and
/// scans, the same whichever one produced it. Puzzle generation is left to
/// the caller, which knows how to run it off the main isolate.
library;

export 'src/pdf_layout.dart';
export 'src/pdf_puzzle.dart';
