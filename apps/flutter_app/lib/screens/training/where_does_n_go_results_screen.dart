import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/training_board.dart';
import '../../widgets/training/training_format.dart';
import '../../widgets/training/training_results_scaffold.dart';
import 'challenges/where_does_n_go_challenge.dart';
import 'where_does_n_go_screen.dart';

class WhereDoesNGoResultsScreen extends StatelessWidget {
  final TrainingScore score;
  final int? rank;
  final WhereDoesNGoMode mode;

  /// The cell tapped, or null when time ran out.
  final ({int row, int col})? wrongCell;
  final WhereDoesNGoChallenge challenge;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const WhereDoesNGoResultsScreen({
    super.key,
    required this.score,
    required this.rank,
    required this.mode,
    required this.wrongCell,
    required this.challenge,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final wrong = wrongCell != null;
    final target = 'R${challenge.targetRow + 1}C${challenge.targetCol + 1}';

    return TrainingResultsScaffold(
      title: 'Where Does N Go?',
      icon: wrong ? Icons.close_rounded : Icons.timer_off_outlined,
      iconColor: wrong ? colorScheme.error : colorScheme.onSurfaceVariant,
      heading: wrong ? 'Wrong Cell' : 'Time\'s Up',
      score: TrainingBigScore(
        value: '${score.streak}',
        unit: score.streak == 1 ? 'correct answer' : 'correct answers',
      ),
      rank: rank,
      stats: [
        TrainingStat('Total', formatTrainingTime(score.totalTimeMs)),
        if (score.streak > 0)
          TrainingStat('Avg', '${score.avgTimePerAnswer.toStringAsFixed(1)}s'),
      ],
      details: [
        Divider(color: colorScheme.outlineVariant),
        const SizedBox(height: 8),
        Text(
          wrong
              ? '${challenge.targetDigit} goes in $target'
              : 'The answer was $target',
          style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        TrainingBoard(
          compact: true,
          maxSize: 280,
          cellAt: (r, c) => _cell(colorScheme, r, c),
        ),
        const SizedBox(height: 24),
      ],
      onPlayAgain: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => WhereDoesNGoScreen(
            mode: mode,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        ),
      ),
    );
  }

  TrainingCell _cell(ColorScheme colorScheme, int row, int col) {
    final value = challenge.boardValues[row][col];
    final isTarget = row == challenge.targetRow && col == challenge.targetCol;
    final isWrong = wrongCell?.row == row && wrongCell?.col == col;

    if (isTarget) {
      return TrainingCell(
        background: colorScheme.primary.withValues(alpha: 0.2),
        description: 'answer, ${challenge.targetDigit}',
        child: BoardDigit(
          challenge.targetDigit,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: colorScheme.primary,
          ),
        ),
      );
    }
    return TrainingCell(
      background: isWrong ? colorScheme.error.withValues(alpha: 0.2) : null,
      description: [
        value == 0 ? 'empty' : '$value',
        if (isWrong) 'your answer',
      ].join(', '),
      child: value == 0
          ? null
          : BoardDigit(
              value,
              style: TextStyle(
                fontSize: 10,
                color: colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
    );
  }
}
