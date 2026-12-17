import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../services/storage_service.dart';
import 'strategy_walkthrough_screen.dart';

/// Shows all difficulty levels with descriptions and their required strategies.
class DifficultyReferenceScreen extends StatelessWidget {
  /// Passed on to strategy walkthroughs so they can start practice; the
  /// walkthroughs hide their Practice button without them.
  final StorageService? storage;
  final SettingsService? settings;

  const DifficultyReferenceScreen({super.key, this.storage, this.settings});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Difficulty Levels')),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Keep lines readable on wide windows: centre the text column,
            // but let the whole width scroll.
            final side = ((constraints.maxWidth - 720) / 2).clamp(
              16.0,
              double.infinity,
            );
            return ListView.builder(
              padding: EdgeInsets.fromLTRB(side, 8, side, 32),
              itemCount: difficultyReference.length,
              itemBuilder: (context, index) {
                return _DifficultyCard(
                  info: difficultyReference[index],
                  storage: storage,
                  settings: settings,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _DifficultyCard extends StatelessWidget {
  final DifficultyInfo info;
  final StorageService? storage;
  final SettingsService? settings;
  const _DifficultyCard({required this.info, this.storage, this.settings});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Difficulty header
          Semantics(
            header: true,
            child: Text(
              info.difficulty.label,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Description
          Text(
            info.description,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),

          // Strategy chips
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: info.strategies.map((strategy) {
              final hasGuide = strategyGuides.containsKey(strategy);
              return ActionChip(
                label: Text(
                  strategy.label,
                  style: const TextStyle(fontSize: 13),
                ),
                onPressed: hasGuide
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => StrategyWalkthroughScreen(
                            strategy: strategy,
                            storage: storage,
                            settings: settings,
                          ),
                        ),
                      )
                    : null,
              );
            }).toList(),
          ),

          const SizedBox(height: 12),
          const Divider(height: 1),
        ],
      ),
    );
  }
}
