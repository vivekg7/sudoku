import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/training_format.dart';
import '../../widgets/training/training_results_scaffold.dart';
import 'challenges/number_rush_challenge.dart';
import 'number_rush_screen.dart';

class NumberRushResultsScreen extends StatelessWidget {
  final TrainingScore score;

  /// 1-based leaderboard rank, or null if the run didn't place.
  final int? rank;
  final NumberRushMode mode;

  /// The digit tapped, or null when time ran out.
  final int? wrongAnswer;

  /// The last challenge, shown with its answer after a wrong tap.
  final RushChallenge challenge;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const NumberRushResultsScreen({
    super.key,
    required this.score,
    required this.rank,
    required this.mode,
    required this.wrongAnswer,
    required this.challenge,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final wrong = wrongAnswer != null;

    return TrainingResultsScaffold(
      title: 'Number Rush',
      icon: wrong ? Icons.close_rounded : Icons.timer_off_outlined,
      iconColor: wrong ? colorScheme.error : colorScheme.onSurfaceVariant,
      heading: wrong ? 'Wrong Answer' : 'Time\'s Up',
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
        if (wrong) ...[
          Divider(color: colorScheme.outlineVariant),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 14,
                color: colorScheme.onSurfaceVariant,
              ),
              children: [
                const TextSpan(text: 'You tapped '),
                TextSpan(
                  text: '$wrongAnswer',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.error,
                  ),
                ),
                const TextSpan(text: ', the answer was '),
                TextSpan(
                  text: '${challenge.answer}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          NumberRushHouse(
            challenge: challenge,
            circular: settings.boardLayout == BoardLayout.circular,
            revealAnswer: true,
          ),
          const SizedBox(height: 24),
        ],
      ],
      onPlayAgain: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => NumberRushScreen(
            mode: mode,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        ),
      ),
    );
  }
}
