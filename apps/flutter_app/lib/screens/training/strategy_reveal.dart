import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../strategy_walkthrough_screen.dart';

/// The "here is what you were looking for" block on the strategy games'
/// results: the board, the strategy's name, an optional step description,
/// the strategy's one-line intro, [extra] content and a link to its guide.
class StrategyReveal extends StatelessWidget {
  final StrategyType strategy;
  final Widget board;

  /// What the solver found, e.g. "Naked Pair {3,7} in row 4…".
  final String? description;

  /// Shown after the intro, e.g. which answer the player picked.
  final Widget? extra;

  const StrategyReveal({
    super.key,
    required this.strategy,
    required this.board,
    this.description,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final guide = strategyGuides[strategy];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        board,
        const SizedBox(height: 16),
        Text(
          strategy.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(height: 6),
        if (description != null && description!.isNotEmpty) ...[
          Text(
            description!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (guide != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              guide.intro,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        const SizedBox(height: 8),
        ?extra,
        if (guide != null)
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StrategyWalkthroughScreen(strategy: strategy),
              ),
            ),
            child: Text('Learn ${strategy.label} →'),
          ),
      ],
    );
  }
}
