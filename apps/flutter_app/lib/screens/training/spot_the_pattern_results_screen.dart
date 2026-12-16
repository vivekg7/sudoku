import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/guide/walkthrough_board_widget.dart';
import '../../widgets/training/training_format.dart';
import '../../widgets/training/training_results_scaffold.dart';
import 'challenges/spot_the_pattern_challenge.dart';
import 'spot_the_pattern_screen.dart';
import 'strategy_reveal.dart';

class SpotThePatternResultsScreen extends StatelessWidget {
  final TrainingScore score;
  final int? rank;
  final SpotThePatternMode mode;

  /// The strategy picked, or null when time ran out.
  final StrategyType? wrongAnswer;

  /// The round that ended the run.
  final PatternChallenge challenge;

  /// Each round's strategy and whether the player named it.
  final List<(StrategyType, bool)> roundHistory;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const SpotThePatternResultsScreen({
    super.key,
    required this.score,
    required this.rank,
    required this.mode,
    required this.wrongAnswer,
    required this.challenge,
    required this.roundHistory,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final timedOut = wrongAnswer == null;
    final step = challenge.step;

    return TrainingResultsScaffold(
      title: 'Spot the Pattern',
      icon: timedOut ? Icons.timer_off_outlined : Icons.close_rounded,
      iconColor: timedOut ? colorScheme.onSurfaceVariant : colorScheme.error,
      heading: timedOut ? 'Time\'s Up' : 'Wrong!',
      leading: StrategyReveal(
        strategy: challenge.correctStrategy,
        board: SizedBox(
          height: 280,
          child: WalkthroughBoardWidget(
            board: challenge.boardValues,
            candidates: challenge.candidates,
            highlightCells: {
              for (final c in step.involvedCells) (c.row, c.col),
            },
            eliminateCandidates: {
              for (final e in step.eliminations) (e.row, e.col, e.value),
            },
          ),
        ),
        extra: timedOut
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.close, size: 16, color: colorScheme.error),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'You tapped: ${wrongAnswer!.label}',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
      score: TrainingBigScore(value: '${score.streak}', unit: 'streak'),
      rank: rank,
      stats: [
        TrainingStat('Total', formatTrainingTime(score.totalTimeMs)),
        if (score.streak > 0)
          TrainingStat(
            'Avg/answer',
            '${score.avgTimePerAnswer.toStringAsFixed(1)}s',
          ),
      ],
      details: [
        if (roundHistory.isNotEmpty)
          RoundBreakdown(
            rounds: [
              for (final (strategy, correct) in roundHistory)
                (
                  strategy.label,
                  correct ? RoundOutcome.correct : RoundOutcome.wrong,
                ),
            ],
          ),
      ],
      onPlayAgain: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => SpotThePatternScreen(
            mode: mode,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        ),
      ),
    );
  }
}
