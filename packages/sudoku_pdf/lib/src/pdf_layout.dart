import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sudoku_core/sudoku_core.dart';

import 'pdf_puzzle.dart';

/// Number of pages [buildSudokuPdf] produces for [puzzleCount] puzzles: one
/// page per puzzle, plus one solve-order page per four puzzles when
/// [includeHints] is set.
int sudokuPdfPageCount(int puzzleCount, {required bool includeHints}) =>
    puzzleCount + (includeHints ? (puzzleCount + 3) ~/ 4 : 0);

/// Lays out [puzzles] as an A4 PDF and returns its bytes.
///
/// Each puzzle gets its own page with a QR code that opens it in the app;
/// [includeRoughGrid] adds an empty grid for working below it and
/// [includeQuotes] the puzzle's quote under the title. With [includeHints],
/// solve-order grids follow all the puzzles, four to a page.
///
/// [compress] exists for tests, which read the uncompressed content streams.
Future<Uint8List> buildSudokuPdf(
  List<PdfPuzzle> puzzles, {
  bool includeRoughGrid = false,
  bool includeHints = true,
  bool includeQuotes = true,
  bool compress = true,
}) {
  if (puzzles.isEmpty) {
    throw ArgumentError.value(puzzles, 'puzzles', 'must not be empty');
  }
  final doc = pw.Document(
    title: 'Sudoku Puzzles',
    author: 'Sudoku App',
    compress: compress,
  );

  // Puzzle pages.
  for (final p in puzzles) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => _buildPuzzlePage(
          p,
          includeRoughGrid: includeRoughGrid,
          includeQuotes: includeQuotes,
        ),
      ),
    );
  }

  // Hints pages: solve-order grids, 4 per page in a 2x2 layout.
  if (includeHints) {
    for (var i = 0; i < puzzles.length; i += 4) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(30),
          build: (context) {
            final batch = puzzles.sublist(i, (i + 4).clamp(0, puzzles.length));
            return pw.Column(
              children: [
                pw.Text(
                  'Hints - Solve Order',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Numbers show the order in which cells can be solved',
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey600,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Expanded(
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          children: [
                            _buildSolveOrderEntry(batch[0], compact: true),
                            if (batch.length > 2) ...[
                              pw.SizedBox(height: 16),
                              _buildSolveOrderEntry(batch[2], compact: true),
                            ],
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 20),
                      pw.Expanded(
                        child: pw.Column(
                          children: [
                            if (batch.length > 1)
                              _buildSolveOrderEntry(batch[1], compact: true),
                            if (batch.length > 3) ...[
                              pw.SizedBox(height: 16),
                              _buildSolveOrderEntry(batch[3], compact: true),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    }
  }

  return doc.save();
}

pw.Widget _buildPuzzlePage(
  PdfPuzzle puzzle, {
  bool includeRoughGrid = false,
  bool includeQuotes = true,
}) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      pw.Text(
        'Puzzle ${puzzle.number} - ${puzzle.puzzle.difficulty.label}',
        style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
      ),
      if (includeQuotes) _buildQuoteLine(puzzle.puzzle.quoteId),
      pw.SizedBox(height: 16),
      pw.Center(child: _buildGrid(puzzle.puzzle.initialBoard)),
      if (includeRoughGrid) ...[
        pw.SizedBox(height: 12),
        pw.Text(
          'Rough work',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
        ),
        pw.SizedBox(height: 4),
        pw.Center(child: _buildEmptyGrid(width: 440, height: 220)),
      ],
      pw.Spacer(),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.end,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.BarcodeWidget(
                data: puzzle.qrData,
                barcode: pw.Barcode.qrCode(),
                width: 60,
                height: 60,
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Scan to play',
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

pw.Widget _buildQuoteLine(int? quoteId) {
  if (quoteId == null) return pw.SizedBox(height: 4);
  final quote = QuoteRepository.instance.getById(quoteId);
  if (quote == null) return pw.SizedBox(height: 4);

  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 8, left: 20, right: 20),
    child: pw.Text(
      _latin1('"${quote.text}" - ${quote.author}'),
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        fontSize: 9,
        fontStyle: pw.FontStyle.italic,
        color: PdfColors.grey700,
      ),
    ),
  );
}

/// Replacements for characters outside Latin-1 that the quotes use.
const _latin1Fallbacks = {
  '\u2013': '-', // en dash
  '\u2014': '-', // em dash
  '\u2018': "'",
  '\u2019': "'",
  '\u201C': '"',
  '\u201D': '"',
  '\u2026': '...',
  '\u0100': 'A', // macrons, as in romanised Japanese and Sanskrit
  '\u0101': 'a',
  '\u0112': 'E',
  '\u0113': 'e',
  '\u012A': 'I',
  '\u012B': 'i',
  '\u014C': 'O',
  '\u014D': 'o',
  '\u016A': 'U',
  '\u016B': 'u',
};

/// Makes [text] printable with the built-in PDF fonts.
///
/// Helvetica and friends only cover Latin-1; any other character is drawn
/// as an empty placeholder box, so "Bashō" would print as "Bash□". Known
/// characters get an ASCII stand-in and anything else becomes "?".
String _latin1(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    out.write(rune <= 0xFF ? char : _latin1Fallbacks[char] ?? '?');
  }
  return out.toString();
}

pw.Widget _buildGrid(Board board, [double gridSize = 360.0]) {
  final cellSize = gridSize / 9;

  return pw.Container(
    width: gridSize,
    height: gridSize,
    child: pw.Table(
      border: pw.TableBorder.all(width: 2.0),
      defaultColumnWidth: const pw.FlexColumnWidth(),
      children: [
        for (var boxRow = 0; boxRow < 3; boxRow++)
          pw.TableRow(
            children: [
              for (var boxCol = 0; boxCol < 3; boxCol++)
                _buildBox(board, boxRow, boxCol, cellSize),
            ],
          ),
      ],
    ),
  );
}

/// An empty 9x9 grid for rough work (rectangular).
pw.Widget _buildEmptyGrid({double width = 360, double height = 360}) {
  final cellW = width / 9;
  final cellH = height / 9;

  return pw.Container(
    width: width,
    height: height,
    child: pw.Table(
      border: pw.TableBorder.all(width: 2.0),
      defaultColumnWidth: const pw.FlexColumnWidth(),
      children: [
        for (var boxRow = 0; boxRow < 3; boxRow++)
          pw.TableRow(
            children: [
              for (var boxCol = 0; boxCol < 3; boxCol++)
                pw.Table(
                  border: pw.TableBorder.all(
                    width: 0.5,
                    color: PdfColors.grey400,
                  ),
                  defaultColumnWidth: const pw.FlexColumnWidth(),
                  children: [
                    for (var r = 0; r < 3; r++)
                      pw.TableRow(
                        children: [
                          for (var c = 0; c < 3; c++)
                            pw.Container(width: cellW, height: cellH),
                        ],
                      ),
                  ],
                ),
            ],
          ),
      ],
    ),
  );
}

pw.Widget _buildBox(Board board, int boxRow, int boxCol, double cellSize) {
  return pw.Table(
    border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey400),
    defaultColumnWidth: const pw.FlexColumnWidth(),
    children: [
      for (var r = 0; r < 3; r++)
        pw.TableRow(
          children: [
            for (var c = 0; c < 3; c++)
              _buildCell(board, boxRow * 3 + r, boxCol * 3 + c, cellSize),
          ],
        ),
    ],
  );
}

pw.Widget _buildCell(Board board, int row, int col, double cellSize) {
  final cell = board.getCell(row, col);
  return pw.Container(
    width: cellSize,
    height: cellSize,
    alignment: pw.Alignment.center,
    child: cell.isGiven
        ? pw.Text(
            '${cell.value}',
            style: pw.TextStyle(
              fontSize: cellSize * 0.55,
              fontWeight: pw.FontWeight.bold,
            ),
          )
        : pw.SizedBox(),
  );
}

/// A solve-order grid: shows the step number each cell was solved at.
pw.Widget _buildSolveOrderEntry(PdfPuzzle puzzle, {bool compact = false}) {
  final gridSize = compact ? 220.0 : 280.0;
  final cellSize = gridSize / 9;
  final board = puzzle.puzzle.initialBoard;
  final order = puzzle.solveOrder;

  return pw.Column(
    children: [
      pw.Text(
        'Puzzle ${puzzle.number} - ${puzzle.puzzle.difficulty.label}',
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 8),
      pw.Container(
        width: gridSize,
        height: gridSize,
        child: pw.Table(
          border: pw.TableBorder.all(width: 2.0),
          defaultColumnWidth: const pw.FlexColumnWidth(),
          children: [
            for (var boxRow = 0; boxRow < 3; boxRow++)
              pw.TableRow(
                children: [
                  for (var boxCol = 0; boxCol < 3; boxCol++)
                    pw.Table(
                      border: pw.TableBorder.all(
                        width: 0.5,
                        color: PdfColors.grey400,
                      ),
                      defaultColumnWidth: const pw.FlexColumnWidth(),
                      children: [
                        for (var r = 0; r < 3; r++)
                          pw.TableRow(
                            children: [
                              for (var c = 0; c < 3; c++)
                                _buildOrderCell(
                                  board,
                                  order,
                                  boxRow * 3 + r,
                                  boxCol * 3 + c,
                                  cellSize,
                                ),
                            ],
                          ),
                      ],
                    ),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

pw.Widget _buildOrderCell(
  Board board,
  List<List<int>> order,
  int row,
  int col,
  double cellSize,
) {
  final isGiven = board.getCell(row, col).isGiven;
  final stepNum = order[row][col];

  return pw.Container(
    width: cellSize,
    height: cellSize,
    alignment: pw.Alignment.center,
    decoration: isGiven
        ? const pw.BoxDecoration(color: PdfColors.grey200)
        : null,
    child: isGiven
        ? pw.SizedBox()
        : pw.Text(
            stepNum > 0 ? '$stepNum' : '',
            style: pw.TextStyle(
              fontSize: cellSize * 0.4,
              color: PdfColors.grey700,
            ),
          ),
  );
}
