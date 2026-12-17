import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/theme/app_theme.dart';
import 'package:sudoku_core/sudoku_core.dart';

void main() {
  group('highlight strength', () {
    SudokuColors at(double strength, {bool dark = false}) => buildAppTheme(
      Colors.blue,
      dark ? Brightness.dark : Brightness.light,
      highlightStrength: strength,
    ).extension<SudokuColors>()!;

    test('the default strength draws the built-in tints unchanged', () {
      for (final dark in [false, true]) {
        final colors = at(0.5, dark: dark);
        expect(colors.relatedAlpha, closeTo(colors.highlightAlpha, 1e-9));
        expect(colors.sameDigitAlpha, closeTo(colors.highlightAlpha, 1e-9));
      }
    });

    test('runs from half the tint to fully opaque', () {
      final base = SudokuColors.dark.highlightAlpha;
      expect(at(0, dark: true).relatedAlpha, closeTo(base / 2, 1e-9));
      expect(at(1, dark: true).relatedAlpha, closeTo(1.0, 1e-9));
      expect(
        at(0.75, dark: true).relatedAlpha,
        greaterThan(at(0.5, dark: true).relatedAlpha),
      );
    });

    test('same-digit stays fainter than the selected cell', () {
      expect(at(1).sameDigitAlpha, SudokuColors.maxSameDigitAlpha);
      expect(at(1, dark: true).sameDigitAlpha, SudokuColors.maxSameDigitAlpha);
      expect(SudokuColors.maxSameDigitAlpha, lessThan(1.0));
    });

    test('the same-digit cap never drops a theme below its default', () {
      final colors = SudokuColors.highContrastLight.copyWith(
        highlightStrength: 1,
      );
      expect(
        colors.highlightAlpha,
        greaterThan(SudokuColors.maxSameDigitAlpha),
      );
      expect(colors.sameDigitAlpha, closeTo(colors.highlightAlpha, 1e-9));
    });
  });

  group('color marks', () {
    test('every theme variant has a color for each mark name', () {
      expect(SudokuColors.colorMarkNames, hasLength(Puzzle.colorCount));
      for (final colors in [
        SudokuColors.light,
        SudokuColors.dark,
        SudokuColors.highContrastLight,
        SudokuColors.highContrastDark,
      ]) {
        expect(
          colors.colorMarks,
          hasLength(SudokuColors.colorMarkNames.length),
        );
        expect(colors.colorMarks.toSet(), hasLength(colors.colorMarks.length));
      }
    });
  });
}
