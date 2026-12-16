import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import 'stats_card.dart';

/// Grid showing games count + avg time per difficulty. All-tab only.
class StatsDifficultySummaryCard extends StatelessWidget {
  final StatsStore store;

  const StatsDifficultySummaryCard({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final all = store.all;
    final byDifficulty = all.gamesByDifficulty;
    final avgByDifficulty = all.averageTimeByDifficulty;
    if (byDifficulty.isEmpty) return const SizedBox.shrink();

    return StatsCard(
      title: 'By Difficulty',
      children: [
        for (final d in Difficulty.values)
          if (byDifficulty.containsKey(d))
            StatRow(
              d.label,
              '${byDifficulty[d]} games, avg ${formatTime(avgByDifficulty[d]?.round())}',
            ),
      ],
    );
  }
}
