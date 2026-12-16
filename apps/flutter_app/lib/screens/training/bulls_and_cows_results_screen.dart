import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/training_format.dart';
import '../../widgets/training/training_results_scaffold.dart';
import 'bulls_and_cows_screen.dart';
import 'challenges/bulls_and_cows_logic.dart';

class BullsAndCowsResultsScreen extends StatelessWidget {
  final TrainingScore score;
  final int? rank;
  final BullsAndCowsMode mode;
  final bool solved;
  final List<int> secret;
  final List<BullsAndCowsGuess> guesses;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const BullsAndCowsResultsScreen({
    super.key,
    required this.score,
    required this.rank,
    required this.mode,
    required this.solved,
    required this.secret,
    required this.guesses,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final guessCount = guesses.where((g) => !g.timedOut).length;

    return TrainingResultsScaffold(
      title: 'Bulls & Cows',
      icon: solved ? Icons.emoji_events_outlined : Icons.close_rounded,
      iconColor: solved ? colorScheme.primary : colorScheme.error,
      heading: solved ? 'Cracked it!' : 'Not this time',
      score: solved
          ? TrainingBigScore(
              value: '$guessCount',
              unit: guessCount == 1 ? 'guess' : 'guesses',
            )
          : _SecretReveal(secret: secret),
      rank: rank,
      stats: [
        TrainingStat('Total', formatTrainingTime(score.totalTimeMs)),
        if (guessCount > 0)
          TrainingStat(
            'Avg/guess',
            formatTrainingTime(score.totalTimeMs ~/ guessCount),
          ),
      ],
      details: [
        Divider(color: colorScheme.outlineVariant),
        const SizedBox(height: 8),
        Text(
          'Guess History',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < guesses.length; i++)
          BullsAndCowsGuessRow(index: i, guess: guesses[i], dense: true),
        const SizedBox(height: 16),
      ],
      onPlayAgain: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => BullsAndCowsScreen(
            mode: mode,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        ),
      ),
    );
  }
}

/// "The number was" and the secret's digits, for a lost game.
class _SecretReveal extends StatelessWidget {
  final List<int> secret;

  const _SecretReveal({required this.secret});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'The number was ${secret.join(' ')}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'The number was',
            style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final digit in secret)
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$digit',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
