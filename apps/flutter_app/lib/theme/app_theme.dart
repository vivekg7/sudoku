import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Semantic colors for Sudoku-specific UI elements.
///
/// Access via `Theme.of(context).extension<SudokuColors>()!`.
@immutable
class SudokuColors extends ThemeExtension<SudokuColors> {
  // Hint panel - nudge level
  final Color nudgeBg;
  final Color nudgeBorder;
  final Color nudgeAccent;

  // Hint panel - strategy level
  final Color strategyBg;
  final Color strategyBorder;
  final Color strategyAccent;

  // Hint panel - answer level
  final Color answerBg;
  final Color answerBorder;
  final Color answerAccent;

  // Cell highlights
  final Color hintPlacement;
  final Color hintInvolved;
  final Color conflictSelected;
  final Color conflict;

  // Misc
  final Color bookmark;

  /// The player's color marks, in [colorMarkNames] order: color mark `n`
  /// is `colorMarks[n - 1]`. Light enough (or, in dark themes, deep
  /// enough) for digits and notes to stay readable on top.
  final List<Color> colorMarks;

  /// Spoken and tooltip names of [colorMarks].
  static const colorMarkNames = [
    'Yellow',
    'Orange',
    'Pink',
    'Purple',
    'Blue',
    'Cyan',
    'Green',
    'Gray',
  ];

  // Board grid lines, shared by the game board, the analysis heatmap and the
  // guide boards so every grid looks the same.
  final Color gridThick;
  final Color gridThin;

  /// Opacity of the related-cell and same-digit highlights at the default
  /// [highlightStrength]. Darker surfaces need a stronger tint to stay
  /// visible; AMOLED black needs the most.
  final double highlightAlpha;

  /// The player's highlight strength setting, 0 (subtle) to 1 (strong);
  /// 0.5 draws [highlightAlpha] as is. Dim screens wash out the default
  /// tints, so players can raise them.
  final double highlightStrength;

  /// Opacity of the row, column and box highlight: [highlightAlpha] scaled
  /// by [highlightStrength], from half of it up to fully opaque.
  double get relatedAlpha => highlightStrength <= 0.5
      ? highlightAlpha * (0.5 + highlightStrength)
      : highlightAlpha + (1 - highlightAlpha) * (highlightStrength - 0.5) * 2;

  /// Opacity of the same-digit highlight. The selected cell is the same
  /// colour fully opaque, so this is capped well below that to keep the
  /// selection easy to pick out: on a dark surface even 0.7 is hard to tell
  /// from opaque. The cap never pulls a theme below its own default, which
  /// matters for the high-contrast themes that already start above it.
  double get sameDigitAlpha =>
      math.min(relatedAlpha, math.max(highlightAlpha, maxSameDigitAlpha));

  /// See [sameDigitAlpha].
  static const double maxSameDigitAlpha = 0.55;

  const SudokuColors({
    required this.nudgeBg,
    required this.nudgeBorder,
    required this.nudgeAccent,
    required this.strategyBg,
    required this.strategyBorder,
    required this.strategyAccent,
    required this.answerBg,
    required this.answerBorder,
    required this.answerAccent,
    required this.hintPlacement,
    required this.hintInvolved,
    required this.conflictSelected,
    required this.conflict,
    required this.bookmark,
    required this.colorMarks,
    required this.gridThick,
    required this.gridThin,
    required this.highlightAlpha,
    this.highlightStrength = 0.5,
  });

  static const light = SudokuColors(
    // Nudge: warm amber
    nudgeBg: Color(0xFFFFF8E1),
    nudgeBorder: Color(0xFFFFE082),
    nudgeAccent: Color(0xFFF9A825),
    // Strategy: cool blue
    strategyBg: Color(0xFFE3F2FD),
    strategyBorder: Color(0xFF90CAF9),
    strategyAccent: Color(0xFF1565C0),
    // Answer: fresh green
    answerBg: Color(0xFFE8F5E9),
    answerBorder: Color(0xFFA5D6A7),
    answerAccent: Color(0xFF2E7D32),
    // Cell highlights
    hintPlacement: Color(0xFFC8E6C9),
    hintInvolved: Color(0xFFFFE0B2),
    conflictSelected: Color(0xFFFFCDD2),
    conflict: Color(0xFFFFEBEE),
    // Misc
    bookmark: Color(0xFFF9A825),
    // Material 200 tones (Gray 400).
    colorMarks: [
      Color(0xFFFFF59D),
      Color(0xFFFFCC80),
      Color(0xFFF48FB1),
      Color(0xFFCE93D8),
      Color(0xFF90CAF9),
      Color(0xFF80DEEA),
      Color(0xFFA5D6A7),
      Color(0xFFBDBDBD),
    ],
    gridThick: Color(0xFF424242),
    gridThin: Color(0xFFBDBDBD),
    highlightAlpha: 0.4,
  );

  static const dark = SudokuColors(
    // Nudge: deep brown-amber
    nudgeBg: Color(0xFF3E2723),
    nudgeBorder: Color(0xFF8D6E63),
    nudgeAccent: Color(0xFFFFB74D),
    // Strategy: deep navy
    strategyBg: Color(0xFF162640),
    strategyBorder: Color(0xFF42A5F5),
    strategyAccent: Color(0xFF64B5F6),
    // Answer: deep forest
    answerBg: Color(0xFF15301A),
    answerBorder: Color(0xFF66BB6A),
    answerAccent: Color(0xFF81C784),
    // Cell highlights - opaque equivalents of previous alpha-blended colors
    hintPlacement: Color(0xFF1A3A1C),
    hintInvolved: Color(0xFF3D2200),
    conflictSelected: Color(0xFF4A1414),
    conflict: Color(0xFF2E1010),
    // Misc
    bookmark: Color(0xFFF9A825),
    // Deep, muted tones that light digits stay readable on.
    colorMarks: [
      Color(0xFF5E5418),
      Color(0xFF6B3E12),
      Color(0xFF6A1F45),
      Color(0xFF4B2766),
      Color(0xFF1A4373),
      Color(0xFF0F5159),
      Color(0xFF1F5024),
      Color(0xFF4A4A4A),
    ],
    // Overridden from the colour scheme's outlines in [buildAppTheme].
    gridThick: Color(0xFF938F99),
    gridThin: Color(0xFF49454F),
    highlightAlpha: 0.3,
  );

  /// Light palette for the system "increase contrast" setting: darker
  /// accents and borders, stronger cell tints, near-black grid lines.
  static const highContrastLight = SudokuColors(
    nudgeBg: Color(0xFFFFF3CD),
    nudgeBorder: Color(0xFF7A4F00),
    nudgeAccent: Color(0xFF7A4F00),
    strategyBg: Color(0xFFDCEBFB),
    strategyBorder: Color(0xFF0D47A1),
    strategyAccent: Color(0xFF0D47A1),
    answerBg: Color(0xFFDDF0DE),
    answerBorder: Color(0xFF1B5E20),
    answerAccent: Color(0xFF1B5E20),
    hintPlacement: Color(0xFFA5D6A7),
    hintInvolved: Color(0xFFFFCC80),
    conflictSelected: Color(0xFFEF9A9A),
    conflict: Color(0xFFFFCDD2),
    bookmark: Color(0xFF7A4F00),
    // Material 300 tones (Gray 500): further from white.
    colorMarks: [
      Color(0xFFFFF176),
      Color(0xFFFFB74D),
      Color(0xFFF06292),
      Color(0xFFBA68C8),
      Color(0xFF64B5F6),
      Color(0xFF4DD0E1),
      Color(0xFF81C784),
      Color(0xFF9E9E9E),
    ],
    gridThick: Color(0xFF000000),
    gridThin: Color(0xFF616161),
    highlightAlpha: 0.65,
  );

  /// Dark palette for the system "increase contrast" setting.
  static const highContrastDark = SudokuColors(
    nudgeBg: Color(0xFF2B1A00),
    nudgeBorder: Color(0xFFFFD54F),
    nudgeAccent: Color(0xFFFFD54F),
    strategyBg: Color(0xFF0B1A33),
    strategyBorder: Color(0xFF90CAF9),
    strategyAccent: Color(0xFF90CAF9),
    answerBg: Color(0xFF0C2410),
    answerBorder: Color(0xFFA5D6A7),
    answerAccent: Color(0xFFA5D6A7),
    hintPlacement: Color(0xFF2E5E31),
    hintInvolved: Color(0xFF5A3600),
    conflictSelected: Color(0xFF8B2323),
    conflict: Color(0xFF5C1A1A),
    bookmark: Color(0xFFFFD54F),
    // Brighter than the dark set: further from black, still under white
    // digits.
    colorMarks: [
      Color(0xFF7A6D10),
      Color(0xFF8A4A0A),
      Color(0xFF8A2257),
      Color(0xFF63308A),
      Color(0xFF1F5596),
      Color(0xFF106570),
      Color(0xFF27672E),
      Color(0xFF616161),
    ],
    gridThick: Color(0xFFFFFFFF),
    gridThin: Color(0xFF9E9E9E),
    highlightAlpha: 0.6,
  );

  @override
  SudokuColors copyWith({
    Color? nudgeBg,
    Color? nudgeBorder,
    Color? nudgeAccent,
    Color? strategyBg,
    Color? strategyBorder,
    Color? strategyAccent,
    Color? answerBg,
    Color? answerBorder,
    Color? answerAccent,
    Color? hintPlacement,
    Color? hintInvolved,
    Color? conflictSelected,
    Color? conflict,
    Color? bookmark,
    List<Color>? colorMarks,
    Color? gridThick,
    Color? gridThin,
    double? highlightAlpha,
    double? highlightStrength,
  }) {
    return SudokuColors(
      nudgeBg: nudgeBg ?? this.nudgeBg,
      nudgeBorder: nudgeBorder ?? this.nudgeBorder,
      nudgeAccent: nudgeAccent ?? this.nudgeAccent,
      strategyBg: strategyBg ?? this.strategyBg,
      strategyBorder: strategyBorder ?? this.strategyBorder,
      strategyAccent: strategyAccent ?? this.strategyAccent,
      answerBg: answerBg ?? this.answerBg,
      answerBorder: answerBorder ?? this.answerBorder,
      answerAccent: answerAccent ?? this.answerAccent,
      hintPlacement: hintPlacement ?? this.hintPlacement,
      hintInvolved: hintInvolved ?? this.hintInvolved,
      conflictSelected: conflictSelected ?? this.conflictSelected,
      conflict: conflict ?? this.conflict,
      bookmark: bookmark ?? this.bookmark,
      colorMarks: colorMarks ?? this.colorMarks,
      gridThick: gridThick ?? this.gridThick,
      gridThin: gridThin ?? this.gridThin,
      highlightAlpha: highlightAlpha ?? this.highlightAlpha,
      highlightStrength: highlightStrength ?? this.highlightStrength,
    );
  }

  @override
  SudokuColors lerp(SudokuColors? other, double t) {
    if (other is! SudokuColors) return this;
    return SudokuColors(
      nudgeBg: Color.lerp(nudgeBg, other.nudgeBg, t)!,
      nudgeBorder: Color.lerp(nudgeBorder, other.nudgeBorder, t)!,
      nudgeAccent: Color.lerp(nudgeAccent, other.nudgeAccent, t)!,
      strategyBg: Color.lerp(strategyBg, other.strategyBg, t)!,
      strategyBorder: Color.lerp(strategyBorder, other.strategyBorder, t)!,
      strategyAccent: Color.lerp(strategyAccent, other.strategyAccent, t)!,
      answerBg: Color.lerp(answerBg, other.answerBg, t)!,
      answerBorder: Color.lerp(answerBorder, other.answerBorder, t)!,
      answerAccent: Color.lerp(answerAccent, other.answerAccent, t)!,
      hintPlacement: Color.lerp(hintPlacement, other.hintPlacement, t)!,
      hintInvolved: Color.lerp(hintInvolved, other.hintInvolved, t)!,
      conflictSelected: Color.lerp(
        conflictSelected,
        other.conflictSelected,
        t,
      )!,
      conflict: Color.lerp(conflict, other.conflict, t)!,
      bookmark: Color.lerp(bookmark, other.bookmark, t)!,
      colorMarks: [
        for (var i = 0; i < colorMarks.length; i++)
          Color.lerp(colorMarks[i], other.colorMarks[i], t)!,
      ],
      gridThick: Color.lerp(gridThick, other.gridThick, t)!,
      gridThin: Color.lerp(gridThin, other.gridThin, t)!,
      highlightAlpha: lerpDouble(highlightAlpha, other.highlightAlpha, t)!,
      highlightStrength: lerpDouble(
        highlightStrength,
        other.highlightStrength,
        t,
      )!,
    );
  }
}

/// Builds the app [ThemeData] for the given [seedColor] and [brightness].
///
/// Set [amoled] to true for a pure-black dark theme optimized for OLED screens.
/// Set [highContrast] for the variant [MaterialApp] switches to when the
/// platform asks for more contrast (MediaQuery.highContrastOf).
/// [highlightStrength] is the player's setting, see
/// [SudokuColors.highlightStrength].
ThemeData buildAppTheme(
  Color seedColor,
  Brightness brightness, {
  bool amoled = false,
  bool highContrast = false,
  double highlightStrength = 0.5,
}) {
  final isDark = brightness == Brightness.dark;
  final isAmoled = amoled && isDark;
  var colorScheme = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
    contrastLevel: highContrast ? 1.0 : 0.0,
  );

  if (isAmoled) {
    colorScheme = colorScheme.copyWith(
      surface: const Color(0xFF000000),
      surfaceDim: const Color(0xFF000000),
      surfaceContainerLowest: const Color(0xFF000000),
      surfaceContainerLow: const Color(0xFF0C0C0C),
      surfaceContainer: const Color(0xFF141414),
      surfaceContainerHigh: const Color(0xFF1C1C1C),
      surfaceContainerHighest: const Color(0xFF252525),
    );
  }

  SudokuColors sudokuColors;
  if (highContrast) {
    sudokuColors = isDark
        ? SudokuColors.highContrastDark
        : SudokuColors.highContrastLight;
  } else if (isDark) {
    sudokuColors = SudokuColors.dark.copyWith(
      gridThick: colorScheme.outline,
      gridThin: colorScheme.outlineVariant,
      highlightAlpha: isAmoled ? 0.5 : null,
    );
  } else {
    sudokuColors = SudokuColors.light;
  }
  sudokuColors = sudokuColors.copyWith(highlightStrength: highlightStrength);

  return ThemeData(
    colorScheme: colorScheme,
    appBarTheme: AppBarTheme(
      centerTitle: true,
      scrolledUnderElevation: isAmoled ? 0 : 0.5,
      backgroundColor: isAmoled ? const Color(0xFF000000) : null,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
    ),
    dividerTheme: const DividerThemeData(space: 1, indent: 16, endIndent: 16),
    extensions: [sudokuColors],
  );
}
