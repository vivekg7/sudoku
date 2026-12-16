import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import 'stats_card.dart';

class StatsOverviewCard extends StatelessWidget {
  final StatsSlice slice;

  const StatsOverviewCard({super.key, required this.slice});

  @override
  Widget build(BuildContext context) {
    return StatsCard(
      title: 'Overview',
      children: [
        StatRow('Games played', '${slice.totalGames}'),
        StatRow('Solved', '${slice.completedGames}'),
        StatRow('Analyzed', '${slice.analyzedGames}'),
        StatRow('Abandoned', '${slice.abandonedGames}'),
        StatRow(
          'Solve rate',
          '${(slice.completionRate * 100).toStringAsFixed(0)}%',
        ),
        StatRow(
          'Solved without hints',
          '${(slice.noHintRate * 100).toStringAsFixed(0)}%',
        ),
        StatRow('Total mistakes', '${slice.totalMistakes}'),
        StatRow('Avg mistakes/solve', slice.averageMistakes.toStringAsFixed(1)),
      ],
    );
  }
}
