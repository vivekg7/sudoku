import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/pdf_service.dart';
import 'package:sudoku_core/sudoku_core.dart';

void main() {
  test('generatePdf reports progress per puzzle and returns a PDF', () async {
    final progress = <int>[];
    final bytes = await PdfService().generatePdf(
      3,
      Difficulty.beginner,
      onProgress: progress.add,
    );

    expect(progress, [1, 2, 3]);
    expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
  });
}
