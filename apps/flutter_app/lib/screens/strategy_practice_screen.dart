import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../services/storage_service.dart';
import 'game_screen.dart';
import 'strategy_walkthrough_screen.dart';

/// Opens a full game that needs [strategy] (see [PracticeGenerator]).
void startPractice(
  BuildContext context, {
  required StrategyType strategy,
  required StorageService storage,
  required SettingsService settings,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GameScreen(
        difficulty: strategy.tier,
        storage: storage,
        settings: settings,
        practiceStrategy: strategy,
      ),
    ),
  );
}

/// Lists every strategy that can be practised, by level. Tapping one plays a
/// whole puzzle that cannot be finished without it (or something at least
/// as hard): the step from reading about a strategy to finding it alone.
class StrategyPracticeScreen extends StatelessWidget {
  final StorageService storage;
  final SettingsService settings;

  const StrategyPracticeScreen({
    super.key,
    required this.storage,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final items = <Object>[
      for (final tier in Difficulty.values) ...[
        tier,
        for (final s in StrategyType.ofTier(tier))
          if (PracticeGenerator.canPractice(s)) s,
      ],
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Strategy Practice')),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = ((constraints.maxWidth - 720) / 2).clamp(
              0.0,
              double.infinity,
            );
            return ListView.builder(
              padding: EdgeInsets.fromLTRB(side, 8, side, 24),
              itemCount: items.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Text(
                      'Pick a strategy to play a full puzzle that needs it. '
                      'When you get stuck, that strategy is the way on.',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }
                final item = items[index - 1];
                if (item is Difficulty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                    child: Semantics(
                      header: true,
                      child: Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  );
                }
                final strategy = item as StrategyType;
                return ListTile(
                  title: Text(strategy.label),
                  subtitle:
                      PracticeGenerator.bundledStrategies.contains(strategy)
                      ? Text(
                          'Rare: from a set of '
                          '${bundledPracticePuzzles[strategy]!.length} '
                          'puzzles',
                        )
                      : null,
                  leading: Icon(
                    Icons.play_circle_outline,
                    color: colorScheme.primary,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.menu_book_outlined),
                    tooltip: 'Read the ${strategy.label} guide',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => StrategyWalkthroughScreen(
                          strategy: strategy,
                          storage: storage,
                          settings: settings,
                        ),
                      ),
                    ),
                  ),
                  onTap: () => startPractice(
                    context,
                    strategy: strategy,
                    storage: storage,
                    settings: settings,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
