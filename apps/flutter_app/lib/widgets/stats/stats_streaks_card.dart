import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import 'stats_card.dart';

class StatsStreaksCard extends StatelessWidget {
  final StatsSlice slice;

  const StatsStreaksCard({super.key, required this.slice});

  @override
  Widget build(BuildContext context) {
    return StatsCard(
      title: 'Streaks',
      children: [
        StatRow('Current streak', '${slice.currentStreak}'),
        StatRow('Longest streak', '${slice.longestStreak}'),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Puzzles solved in a row. Analyzing or abandoning a game '
            'ends the streak.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
