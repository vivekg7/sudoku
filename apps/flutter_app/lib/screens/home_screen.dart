import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../services/storage_service.dart';
import '../services/training_storage_service.dart';
import '../state/game_state.dart';
import '../widgets/app_logo.dart';
import 'game_screen.dart';
import 'how_to_solve_screen.dart';
import 'pdf_export_screen.dart';
import 'strategy_guide_screen.dart';
import 'saved_games_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'training/training_hub_screen.dart';

class HomeScreen extends StatelessWidget {
  final StorageService storage;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  const HomeScreen({
    super.key,
    required this.storage,
    required this.settings,
    required this.trainingStorage,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Short, wide windows (landscape tablets, desktop) put the
            // navigation beside the difficulty list instead of below it.
            final sideBySide =
                constraints.maxWidth >= 600 &&
                constraints.maxWidth > constraints.maxHeight * 1.2;
            final content = sideBySide
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _playColumn(context),
                      const SizedBox(width: 56),
                      SizedBox(width: 300, child: _navigation(context)),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _playColumn(context),
                      const SizedBox(height: 24),
                      _navigation(context),
                    ],
                  );
            // Scrolls rather than overflowing on short windows or with
            // large text; stays centred when it fits.
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: content,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Logo, the Continue button and the difficulty buttons.
  Widget _playColumn(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppLogo(size: 80),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: storage,
          builder: (context, _) {
            final latest = storage.puzzles.inProgress.firstOrNull;
            if (latest == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: _continueButton(context, latest),
            );
          },
        ),
        Text(
          'Select a difficulty',
          style: TextStyle(
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 32),
        for (final difficulty in Difficulty.values) ...[
          SizedBox(
            width: 220,
            child: Builder(
              builder: (context) {
                final colorScheme = Theme.of(context).colorScheme;
                // 0.0 (Beginner) to 1.0 (Master)
                final t = difficulty.index / (Difficulty.values.length - 1);
                final bg = Color.lerp(
                  colorScheme.secondaryContainer,
                  colorScheme.primary.withValues(alpha: 0.10),
                  t,
                )!;
                return FilledButton.tonal(
                  onPressed: () => _startGame(context, difficulty),
                  style: FilledButton.styleFrom(
                    backgroundColor: bg,
                    foregroundColor: _readableOn(bg, colorScheme),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    difficulty.label,
                    style: const TextStyle(fontSize: 16),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  /// Resumes the most recently saved in-progress game.
  /// The label colour for a difficulty button: onSurface or
  /// onSecondaryContainer, whichever contrasts more with [background] as
  /// drawn over the surface. The button shades run from secondaryContainer
  /// to a faint primary tint, and with the platform's high contrast on
  /// secondaryContainer is so light that onSurface (white in dark mode)
  /// disappears on it.
  static Color _readableOn(Color background, ColorScheme colorScheme) {
    final drawn = Color.alphaBlend(background, colorScheme.surface);
    double contrast(Color c) {
      final a = drawn.computeLuminance(), b = c.computeLuminance();
      return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
    }

    final onSurface = colorScheme.onSurface;
    final onContainer = colorScheme.onSecondaryContainer;
    return contrast(onSurface) >= contrast(onContainer)
        ? onSurface
        : onContainer;
  }

  Widget _continueButton(BuildContext context, PuzzleEntry entry) {
    final time = GameState.formatGameTime(entry.elapsedSeconds);
    return SizedBox(
      width: 220,
      child: FilledButton.icon(
        onPressed: () => _resumeGame(context, entry),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        ),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Continue', style: TextStyle(fontSize: 16)),
            Text(
              '${entry.puzzle.difficulty.label} · $time',
              semanticsLabel: '${entry.puzzle.difficulty.label}, $time played',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navigation(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        _navButton(
          context,
          icon: Icons.save_outlined,
          label: 'Saved',
          onPressed: () => _openSavedGames(context),
        ),
        _navButton(
          context,
          icon: Icons.bar_chart,
          label: 'Stats',
          onPressed: () => _openStats(context),
        ),
        _navButton(
          context,
          icon: Icons.fitness_center,
          label: 'Train',
          onPressed: () => _openTraining(context),
        ),
        _navButton(
          context,
          icon: Icons.picture_as_pdf,
          label: 'PDF',
          onPressed: () => _openPdfExport(context),
        ),
        _navButton(
          context,
          icon: Icons.input,
          label: 'Import',
          onPressed: () => _openScan(context),
        ),
        _navButton(
          context,
          icon: Icons.school_outlined,
          label: 'Learn',
          onPressed: () => _openHowToSolve(context),
        ),
        _navButton(
          context,
          icon: Icons.menu_book_outlined,
          label: 'Strategies',
          onPressed: () => _openStrategyGuide(context),
        ),
        _navButton(
          context,
          icon: Icons.settings,
          label: 'Settings',
          onPressed: () => _openSettings(context),
        ),
      ],
    );
  }

  Widget _navButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    // One named button for screen readers, not an unnamed icon button
    // followed by a stray caption.
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.outlined(
            icon: Icon(icon),
            onPressed: onPressed,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _startGame(BuildContext context, Difficulty difficulty) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(
          difficulty: difficulty,
          storage: storage,
          settings: settings,
        ),
      ),
    );
  }

  void _resumeGame(BuildContext context, PuzzleEntry entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(
          difficulty: entry.puzzle.difficulty,
          storage: storage,
          settings: settings,
          // Play a copy so in-place moves never touch the stored entry.
          resumeEntry: entry.detached(),
        ),
      ),
    );
  }

  void _openTraining(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrainingHubScreen(
          storage: storage,
          settings: settings,
          trainingStorage: trainingStorage,
        ),
      ),
    );
  }

  void _openHowToSolve(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HowToSolveScreen(storage: storage, settings: settings),
      ),
    );
  }

  void _openStrategyGuide(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            StrategyGuideScreen(storage: storage, settings: settings),
      ),
    );
  }

  void _openStats(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => StatsScreen(storage: storage)),
    );
  }

  void _openPdfExport(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PdfExportScreen(settings: settings),
      ),
    );
  }

  void _openScan(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScanScreen(storage: storage, settings: settings),
      ),
    );
  }

  void _openSavedGames(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SavedGamesScreen(storage: storage, settings: settings),
      ),
    );
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          settings: settings,
          storage: storage,
          trainingStorage: trainingStorage,
        ),
      ),
    );
  }
}
