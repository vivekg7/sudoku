import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/training_board.dart';
import '../../widgets/training/training_colors.dart';
import '../../widgets/training/training_format.dart';
import '../../widgets/training/training_results_scaffold.dart';
import 'candidate_fill_screen.dart';
import 'challenges/candidate_fill_challenge.dart';

class CandidateFillResultsScreen extends StatelessWidget {
  final TrainingScore score;
  final int? rank;
  final CandidateFillMode mode;
  final bool timedOut;
  final CandidateFillChallenge challenge;
  final Map<(int, int), Set<int>> playerCandidates;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const CandidateFillResultsScreen({
    super.key,
    required this.score,
    required this.rank,
    required this.mode,
    required this.timedOut,
    required this.challenge,
    required this.playerCandidates,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);
    final errors = timedOut
        ? const <CandidateError>[]
        : candidateErrors(challenge, playerCandidates);
    final summary = candidateSummary(challenge, playerCandidates);
    final percent = summary.total > 0
        ? summary.correct * 100 ~/ summary.total
        : 0;
    final caption = TextStyle(
      fontSize: 13,
      color: colorScheme.onSurfaceVariant,
    );

    return TrainingResultsScaffold(
      title: 'Candidate Fill',
      icon: timedOut ? Icons.timer_off_outlined : Icons.close_rounded,
      iconColor: timedOut ? colorScheme.onSurfaceVariant : colorScheme.error,
      heading: timedOut ? 'Time\'s Up' : 'Not Quite Right',
      score: TrainingBigScore(
        value: '${score.streak}',
        unit: score.streak == 1 ? 'perfect region' : 'perfect regions',
      ),
      rank: rank,
      stats: [
        TrainingStat('Total', formatTrainingTime(score.totalTimeMs)),
        if (score.streak > 0)
          TrainingStat('Avg', '${score.avgTimePerAnswer.toStringAsFixed(1)}s'),
      ],
      details: [
        if (errors.isNotEmpty) ...[
          Divider(color: colorScheme.outlineVariant),
          const SizedBox(height: 8),
          Text(
            '${summary.missed} missed, ${summary.phantom} phantom — '
            '${summary.correct} of ${summary.total} candidates correct '
            '($percent%)',
            style: caption.copyWith(fontWeight: FontWeight.w500),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          _board(context, showPlayer: true),
          const SizedBox(height: 12),
          for (final e in errors)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    e.isMissed
                        ? Icons.add_circle_outline
                        : Icons.remove_circle_outline,
                    size: 16,
                    color: e.isMissed ? colors.success : colors.error,
                    semanticLabel: e.isMissed ? 'Missed' : 'Phantom',
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      e.reason,
                      style: caption.copyWith(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (timedOut) ...[
          Divider(color: colorScheme.outlineVariant),
          const SizedBox(height: 8),
          Text('Here\'s what the candidates should be:', style: caption),
          const SizedBox(height: 12),
          _board(context, showPlayer: false),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
      ],
      onPlayAgain: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => CandidateFillScreen(
            mode: mode,
            settings: settings,
            trainingStorage: trainingStorage,
          ),
        ),
      ),
    );
  }

  /// The board with the target house's candidates. With [showPlayer],
  /// shows the player's answer against the correct one: right candidates
  /// plain, missed ones in the success colour, phantoms struck through in
  /// the error colour. Otherwise just the correct candidates.
  Widget _board(BuildContext context, {required bool showPlayer}) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);

    return TrainingBoard(
      compact: true,
      maxSize: 320,
      cellAt: (r, c) {
        final pos = (r, c);
        final value = challenge.boardValues[r][c];
        final inRegion = challenge.regionCells.contains(pos);
        final background = inRegion
            ? colorScheme.primary.withValues(alpha: 0.08)
            : null;

        if (challenge.emptyCells.contains(pos)) {
          final correct = challenge.correctCandidates[pos]!;
          final player = playerCandidates[pos] ?? const <int>{};
          final shown = showPlayer ? {...correct, ...player} : correct;
          final missed = correct.difference(player);
          final phantom = player.difference(correct);
          return TrainingCell(
            background: background,
            description: showPlayer
                ? [
                    describeCandidates(correct),
                    if (missed.isNotEmpty) 'missed ${missed.join(', ')}',
                    if (phantom.isNotEmpty) 'phantom ${phantom.join(', ')}',
                  ].join(', ')
                : describeCandidates(correct),
            child: CandidateMarks(
              digits: shown,
              styleFor: (d) {
                if (!showPlayer) return null;
                if (missed.contains(d)) {
                  return TextStyle(
                    fontWeight: FontWeight.w500,
                    color: colors.success,
                  );
                }
                if (phantom.contains(d)) {
                  return TextStyle(
                    fontWeight: FontWeight.w500,
                    color: colors.error,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: colors.error,
                  );
                }
                return null;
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
                    color: colorScheme.onSurface.withValues(
                      alpha: inRegion ? 0.7 : 0.4,
                    ),
                  ),
                ),
        );
      },
    );
  }
}
