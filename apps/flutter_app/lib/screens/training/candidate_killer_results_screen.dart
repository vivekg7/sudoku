import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/training_board.dart';
import '../../widgets/training/training_colors.dart';
import '../../widgets/training/training_format.dart';
import '../../widgets/training/training_results_scaffold.dart';
import 'candidate_killer_screen.dart';
import 'challenges/candidate_killer_challenge.dart';
import 'strategy_reveal.dart';

class CandidateKillerResultsScreen extends StatelessWidget {
  final TrainingScore score;
  final int? rank;
  final CandidateKillerMode mode;

  /// True when time ran out; false after a wrong elimination.
  final bool timedOut;

  /// The round that ended the run.
  final KillerChallenge challenge;
  final Set<(int, int, int)> markedEliminations;
  final Set<(int, int, int)> correctEliminations;

  /// Each round's (strategy, eliminations found, eliminations in total).
  final List<(StrategyType, int, int)> roundHistory;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const CandidateKillerResultsScreen({
    super.key,
    required this.score,
    required this.rank,
    required this.mode,
    required this.timedOut,
    required this.challenge,
    required this.markedEliminations,
    required this.correctEliminations,
    required this.roundHistory,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return TrainingResultsScaffold(
      title: 'Candidate Killer',
      icon: timedOut ? Icons.timer_off_outlined : Icons.close_rounded,
      iconColor: timedOut ? colorScheme.onSurfaceVariant : colorScheme.error,
      heading: timedOut ? 'Time\'s Up' : 'Wrong Elimination',
      leading: StrategyReveal(
        strategy: challenge.step.strategy,
        description: challenge.step.description,
        board: _board(context),
      ),
      score: TrainingBigScore(
        value: '${score.streak}',
        unit: score.streak == 1 ? 'round' : 'rounds',
      ),
      rank: rank,
      stats: [
        TrainingStat('Total', formatTrainingTime(score.totalTimeMs)),
        if (score.streak > 0)
          TrainingStat('Avg', '${score.avgTimePerAnswer.toStringAsFixed(1)}s'),
      ],
      details: [
        if (roundHistory.isNotEmpty)
          RoundBreakdown(
            rounds: [
              for (final (strategy, found, total) in roundHistory)
                found == total
                    ? (strategy.label, RoundOutcome.correct)
                    : found > 0
                    ? (
                        '${strategy.label} ($found/$total)',
                        RoundOutcome.partial,
                      )
                    : (strategy.label, RoundOutcome.wrong),
            ],
          ),
      ],
      onPlayAgain: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => CandidateKillerScreen(
            mode: mode,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        ),
      ),
    );
  }

  /// The final board: the pattern's cells highlighted; the player's right
  /// eliminations in the success colour, wrong ones struck through in the
  /// error colour, and missed ones in the warning colour.
  Widget _board(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);
    final involved = {
      for (final c in challenge.step.involvedCells) (c.row, c.col),
    };

    return TrainingBoard(
      compact: true,
      maxSize: 320,
      cellAt: (r, c) {
        final value = challenge.boardValues[r][c];
        final candidates = challenge.candidates[r * 9 + c];
        final background = involved.contains((r, c))
            ? colorScheme.primary.withValues(alpha: 0.1)
            : null;

        if (value == 0 && candidates.isNotEmpty) {
          List<int> where(bool Function(int d) test) => [
            for (final d in candidates)
              if (test(d)) d,
          ];
          final found = where(
            (d) =>
                markedEliminations.contains((r, c, d)) &&
                correctEliminations.contains((r, c, d)),
          );
          final wrong = where(
            (d) =>
                markedEliminations.contains((r, c, d)) &&
                !correctEliminations.contains((r, c, d)),
          );
          final missed = where(
            (d) =>
                !markedEliminations.contains((r, c, d)) &&
                correctEliminations.contains((r, c, d)),
          );
          return TrainingCell(
            background: background,
            description: [
              describeCandidates(candidates),
              if (found.isNotEmpty) 'eliminated ${found.join(', ')}',
              if (wrong.isNotEmpty) 'wrongly eliminated ${wrong.join(', ')}',
              if (missed.isNotEmpty) 'missed ${missed.join(', ')}',
            ].join(', '),
            child: CandidateMarks(
              digits: candidates,
              styleFor: (d) {
                if (found.contains(d)) {
                  return TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.success,
                  );
                }
                if (wrong.contains(d)) {
                  return TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.error,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: colors.error,
                  );
                }
                if (missed.contains(d)) {
                  return TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.warning,
                  );
                }
                return TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                );
              },
            ),
          );
        }
        return TrainingCell(
          background: background,
          description: value == 0 ? 'empty' : '$value',
          child: value == 0
              ? null
              : BoardDigit(
                  value,
                  style: TextStyle(
                    fontSize: 10,
                    color: colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
        );
      },
    );
  }
}
