import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Feedback colours shared by the training games.
///
/// Training screens grade answers as right, partly right or wrong. Those
/// states used to be hard-coded `Colors.green` / `Colors.amber` /
/// `Colors.red`, which ignored the theme and read poorly in dark mode. They
/// now come from the app theme: the hint panel's answer and nudge accents for
/// "right" and "missed", and the colour scheme's error colour for "wrong".
@immutable
class TrainingColors {
  /// A correct answer or a correctly found item.
  final Color success;

  /// Something the player missed, or a run that was only partly right.
  final Color warning;

  /// A wrong answer.
  final Color error;

  const TrainingColors({
    required this.success,
    required this.warning,
    required this.error,
  });

  factory TrainingColors.of(BuildContext context) {
    final theme = Theme.of(context);
    final sudoku = theme.extension<SudokuColors>();
    return TrainingColors(
      success: sudoku?.answerAccent ?? theme.colorScheme.tertiary,
      warning: sudoku?.nudgeAccent ?? theme.colorScheme.secondary,
      error: theme.colorScheme.error,
    );
  }
}
