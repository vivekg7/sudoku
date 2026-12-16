import 'dart:convert';
import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:sudoku_pdf/sudoku_pdf.dart';
import 'package:test/test.dart';

/// A well-known puzzle with a unique solution.
const _givens =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

Puzzle _puzzleFrom(String givens, Difficulty difficulty, {int? quoteId}) {
  final board = Board.fromString(givens);
  final result = Solver().solve(board);
  final solution = board.clone();
  for (final step in result.steps) {
    for (final p in step.placements) {
      solution.getCell(p.row, p.col).setValue(p.value);
    }
  }
  return Puzzle(
    initialBoard: board,
    solution: solution,
    board: board.clone(),
    difficulty: difficulty,
    solveResult: result,
    quoteId: quoteId,
  );
}

/// Reads the uncompressed PDF as Latin-1 so text operators can be searched.
String _pdfText(List<int> bytes) => latin1.decode(bytes);

int _pageCount(String pdf) => RegExp(r'/Type/Page/').allMatches(pdf).length;

void main() {
  group('puzzleQrPayload', () {
    test('keeps the printed format: S, difficulty index, 81 givens', () {
      // Already-printed PDFs carry this exact string; it must never change.
      final puzzle = _puzzleFrom(_givens, Difficulty.hard);
      expect(puzzleQrPayload(puzzle), 'S3$_givens');
    });

    test('encodes every difficulty as its index', () {
      for (final d in Difficulty.values) {
        final payload = puzzleQrPayload(_puzzleFrom(_givens, d));
        expect(payload, hasLength(83));
        expect(payload.substring(0, 2), 'S${d.index}');
      }
    });

    test('uses the initial givens, not the player board', () {
      final puzzle = _puzzleFrom(_givens, Difficulty.easy);
      puzzle.board.getCell(0, 2).setValue(4);
      expect(puzzleQrPayload(puzzle), 'S1$_givens');
    });
  });

  group('solveOrderOf', () {
    test('numbers every empty cell once and leaves givens at 0', () {
      final puzzle = _puzzleFrom(_givens, Difficulty.easy);
      final order = solveOrderOf(puzzle);
      final steps = <int>[];
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          final given = _givens[r * 9 + c] != '0';
          if (given) {
            expect(order[r][c], 0, reason: 'R${r + 1}C${c + 1} is a given');
          } else {
            steps.add(order[r][c]);
          }
        }
      }
      steps.sort();
      expect(steps, [for (var i = 1; i <= steps.length; i++) i]);
    });

    test('re-solves when the puzzle has no cached result', () {
      final cached = _puzzleFrom(_givens, Difficulty.easy);
      final uncached = Puzzle(
        initialBoard: cached.initialBoard,
        solution: cached.solution,
        board: cached.board.clone(),
        difficulty: cached.difficulty,
      );
      expect(solveOrderOf(uncached), solveOrderOf(cached));
    });
  });

  group('PdfPuzzle', () {
    test('fromPuzzle derives payload and solve order', () {
      final puzzle = _puzzleFrom(_givens, Difficulty.medium);
      final p = PdfPuzzle.fromPuzzle(puzzle, number: 4);
      expect(p.number, 4);
      expect(p.qrData, 'S2$_givens');
      expect(p.solveOrder, solveOrderOf(puzzle));
    });

    test('renumbered keeps everything but the number', () {
      final p = PdfPuzzle.fromPuzzle(
        _puzzleFrom(_givens, Difficulty.medium),
        number: 4,
      );
      final q = p.renumbered(1);
      expect(q.number, 1);
      expect(q.qrData, p.qrData);
      expect(q.puzzle, same(p.puzzle));
      expect(q.solveOrder, same(p.solveOrder));
    });
  });

  group('generatePdfPuzzle', () {
    test('is reproducible with a seeded random', () {
      final a = generatePdfPuzzle(
        Difficulty.beginner,
        number: 2,
        random: Random(7),
      );
      final b = generatePdfPuzzle(
        Difficulty.beginner,
        number: 2,
        random: Random(7),
      );
      expect(a.number, 2);
      expect(a.qrData, b.qrData);
      expect(a.qrData, startsWith('S0'));
      expect(a.qrData, hasLength(83));
    });
  });

  group('sudokuPdfPageCount', () {
    test('adds one hint page per four puzzles', () {
      expect(sudokuPdfPageCount(1, includeHints: true), 2);
      expect(sudokuPdfPageCount(4, includeHints: true), 5);
      expect(sudokuPdfPageCount(5, includeHints: true), 7);
      expect(sudokuPdfPageCount(20, includeHints: true), 25);
      expect(sudokuPdfPageCount(5, includeHints: false), 5);
    });
  });

  group('buildSudokuPdf', () {
    final puzzles = [
      for (var i = 0; i < 5; i++)
        PdfPuzzle.fromPuzzle(
          _puzzleFrom(_givens, Difficulty.medium),
          number: i + 1,
        ),
    ];

    test('lays out puzzle pages, then solve-order pages', () async {
      final pdf = _pdfText(
        await buildSudokuPdf(puzzles, includeRoughGrid: true, compress: false),
      );
      expect(_pageCount(pdf), sudokuPdfPageCount(5, includeHints: true));
      expect(pdf, contains('[(Scan)]TJ'));
      expect(pdf, contains('[(Rough)]TJ'));
      expect(pdf, contains('[(Order)]TJ'));
      final puzzleIndex = pdf.indexOf('[(Medium)]TJ');
      final hintsIndex = pdf.indexOf('[(Hints)]TJ');
      expect(puzzleIndex, greaterThan(0));
      expect(hintsIndex, greaterThan(puzzleIndex));
    });

    test('omits hint pages and rough grids when asked', () async {
      final pdf = _pdfText(
        await buildSudokuPdf(
          puzzles.take(3).toList(),
          includeHints: false,
          includeQuotes: false,
          compress: false,
        ),
      );
      expect(_pageCount(pdf), 3);
      expect(pdf, isNot(contains('[(Hints)]TJ')));
      expect(pdf, isNot(contains('[(Rough)]TJ')));
    });

    test('prints quotes outside Latin-1 without placeholder boxes', () async {
      // Quote 104 contains an em dash and quote 135 is by Matsuo Bashō;
      // neither character exists in the built-in PDF fonts.
      final pdf = _pdfText(
        await buildSudokuPdf(
          [
            for (final (i, id) in [104, 135].indexed)
              PdfPuzzle.fromPuzzle(
                _puzzleFrom(_givens, Difficulty.medium, quoteId: id),
                number: i + 1,
              ),
          ],
          includeHints: false,
          compress: false,
        ),
      );
      expect(pdf, contains('[(heroes)]TJ'));
      expect(
        RegExp(r'\[\(heroes\)\]TJ ET BT [^\[]*\[\(-\)\]TJ').hasMatch(pdf),
        isTrue,
        reason: 'the em dash should print as a hyphen',
      );
      expect(pdf, contains('[(Basho)]TJ'));
    });

    test('rejects an empty puzzle list', () {
      expect(() => buildSudokuPdf([]), throwsArgumentError);
    });

    test('produces a compressed PDF by default', () async {
      final bytes = await buildSudokuPdf(puzzles.take(1).toList());
      expect(latin1.decode(bytes.sublist(0, 8)), '%PDF-1.5');
    });
  });
}
