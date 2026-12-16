import 'package:material_ui/material_ui.dart';

import 'training_colors.dart';
import 'training_keys.dart';

/// A labelled figure under the score, e.g. "Total 42.0s".
class TrainingStat {
  final String label;
  final String value;

  const TrainingStat(this.label, this.value);
}

/// Shared frame for every training results screen.
///
/// Top to bottom: an icon and [heading] saying how the run ended, optional
/// [leading] content, the [score], the leaderboard [rank], [stats], optional
/// [details], then "Play Again" and "Back to Training". Enter plays again
/// and Escape goes back.
class TrainingResultsScaffold extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final String heading;

  /// Shown between the heading and the score, e.g. the pattern the player
  /// missed.
  final Widget? leading;

  /// The run's headline figure; usually a [TrainingBigScore].
  final Widget score;

  /// 1-based leaderboard position, or null when the run did not place.
  final int? rank;

  final List<TrainingStat> stats;

  /// Shown below the stats, e.g. what went wrong in the last round.
  final List<Widget> details;

  final VoidCallback onPlayAgain;

  const TrainingResultsScaffold({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.heading,
    this.leading,
    required this.score,
    required this.rank,
    this.stats = const [],
    this.details = const [],
    required this.onPlayAgain,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return TrainingKeyboard(
      onKey: (key) {
        if (!isConfirmKey(key)) return false;
        onPlayAgain();
        return true;
      },
      onEscape: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        appBar: AppBar(title: Text(title), automaticallyImplyLeading: false),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Icon(icon, size: 48, color: iconColor),
                    const SizedBox(height: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        heading,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(height: 16),
                    ],
                    score,
                    const SizedBox(height: 20),
                    if (rank != null) ...[
                      TrainingRankBadge(rank: rank!),
                      const SizedBox(height: 20),
                    ],
                    if (stats.isNotEmpty) ...[
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          for (final stat in stats) _StatChip(stat: stat),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                    ...details,
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 220),
                      child: FilledButton(
                        onPressed: onPlayAgain,
                        child: const Text('Play Again'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 220),
                      child: OutlinedButton(
                        // The results screen replaced the game, so one pop
                        // lands back on the training hub.
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Back to Training'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The big number at the centre of a results screen, with its unit below.
class TrainingBigScore extends StatelessWidget {
  final String value;
  final String unit;

  const TrainingBigScore({super.key, required this.value, required this.unit});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$value $unit',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.w700,
              color: colorScheme.primary,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            unit,
            style: TextStyle(fontSize: 16, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// "New Record!" for first place, "#3 on the leaderboard" otherwise.
class TrainingRankBadge extends StatelessWidget {
  final int rank;

  const TrainingRankBadge({super.key, required this.rank});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (rank == 1) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          'New Record!',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: colorScheme.primary,
          ),
        ),
      );
    }
    return Text(
      '#$rank on the leaderboard',
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final TrainingStat stat;

  const _StatChip({required this.stat});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          stat.value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
        Text(
          stat.label,
          style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// How a round went, for [RoundBreakdown].
enum RoundOutcome { correct, partial, wrong }

/// The "Round breakdown" chips on the strategy games' results.
class RoundBreakdown extends StatelessWidget {
  final List<(String label, RoundOutcome outcome)> rounds;

  const RoundBreakdown({super.key, required this.rounds});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Round breakdown',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final (label, outcome) in rounds)
              _chip(label, switch (outcome) {
                RoundOutcome.correct => ('✓', colors.success),
                RoundOutcome.partial => ('↻', colors.warning),
                RoundOutcome.wrong => ('✗', colors.error),
              }),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _chip(String label, (String, Color) mark) {
    final (symbol, color) = mark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$symbol $label',
        style: TextStyle(fontSize: 12, color: color),
      ),
    );
  }
}
