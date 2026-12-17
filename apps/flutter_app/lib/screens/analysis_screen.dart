import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../theme/app_theme.dart';
import '../services/settings_service.dart';
import '../services/storage_service.dart';
import '../widgets/guide/walkthrough_board_widget.dart';
import 'strategy_walkthrough_screen.dart';

/// Full analysis of a puzzle: strategy breakdown, difficulty scoring,
/// step-by-step solution, solve-order heatmap, and bottleneck cells.
class AnalysisScreen extends StatefulWidget {
  final PuzzleAnalysis analysis;
  final Puzzle puzzle;

  /// Number of cells the player filled before analysis (0 if solved normally).
  final int playerFilledCount;

  /// Hint usage by strategy (empty if no hints used).
  final Map<StrategyType, int> hintStrategyCounts;

  /// Total hints used.
  final int totalHints;

  /// Passed on to strategy walkthroughs so they can start practice; the
  /// walkthroughs hide their Practice button without them.
  final StorageService? storage;
  final SettingsService? settings;

  const AnalysisScreen({
    super.key,
    required this.analysis,
    required this.puzzle,
    this.playerFilledCount = 0,
    this.hintStrategyCounts = const {},
    this.totalHints = 0,
    this.storage,
    this.settings,
  });

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  /// Content is centred and capped at this width on wide windows.
  static const double _maxContentWidth = 720;

  final Set<int> _expandedSteps = {};
  bool _allBoardsExpanded = false;
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _stepKeys = {};

  /// Board state before each step, computed once on first use.
  List<_BoardSnapshot>? _snapshots;

  PuzzleAnalysis get _analysis => widget.analysis;

  List<_BoardSnapshot> get _boardSnapshots =>
      _snapshots ??= _replaySteps(widget.puzzle, _analysis.steps);

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final showPlayerProgress =
        widget.puzzle.completionType == CompletionType.analyzed &&
        widget.playerFilledCount > 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Puzzle Analysis')),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = ((constraints.maxWidth - _maxContentWidth) / 2).clamp(
              16.0,
              double.infinity,
            );
            return CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 16),
                  sliver: SliverList.list(
                    children: [
                      _StrategySummarySection(
                        strategyCounts: _analysis.strategyCounts,
                        hardestStrategy: _analysis.hardestStrategy,
                        totalSteps: _analysis.steps.length,
                        storage: widget.storage,
                        settings: widget.settings,
                      ),
                      const SizedBox(height: 16),
                      _DifficultyBreakdownSection(
                        difficulty: _analysis.difficulty,
                        breakdown: _analysis.scoreBreakdown,
                      ),
                    ],
                  ),
                ),
                // Card.margin is 4, so inset this hand-built card to match.
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: side + 4),
                  sliver: _buildStepByStepSection(colorScheme),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 16, side, 24),
                  sliver: SliverList.list(
                    children: [
                      _SolveOrderHeatmapSection(
                        solveOrder: _analysis.solveOrder,
                        puzzle: widget.puzzle,
                      ),
                      const SizedBox(height: 16),
                      _BottleneckSection(
                        bottlenecks: _analysis.bottlenecks,
                        onTapStep: _scrollToStep,
                      ),
                      if (showPlayerProgress) ...[
                        const SizedBox(height: 16),
                        _PlayerProgressSection(
                          playerFilledCount: widget.playerFilledCount,
                          totalToFill: widget.puzzle.totalToFill,
                          hintStrategyCounts: widget.hintStrategyCounts,
                          totalHints: widget.totalHints,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The step list can run to 80+ steps, each with an optional board, so it
  /// is a lazily built sliver inside a card-styled decoration rather than an
  /// eager column inside a [Card].
  Widget _buildStepByStepSection(ColorScheme colorScheme) {
    final steps = _analysis.steps;
    return DecoratedSliver(
      decoration: BoxDecoration(
        color:
            Theme.of(context).cardTheme.color ??
            colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _SectionHeader(
                  title: 'Step-by-Step Solution',
                  trailing: TextButton.icon(
                    onPressed: () {
                      setState(() {
                        if (_allBoardsExpanded) {
                          _expandedSteps.clear();
                        } else {
                          _expandedSteps.addAll(
                            List.generate(steps.length, (i) => i),
                          );
                        }
                        _allBoardsExpanded = !_allBoardsExpanded;
                      });
                    },
                    icon: Icon(
                      _allBoardsExpanded
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    label: Text(_allBoardsExpanded ? 'Hide all' : 'Show all'),
                  ),
                ),
              ),
            ),
            SliverList.builder(
              itemCount: steps.length,
              itemBuilder: (context, i) => _StepCard(
                key: _stepKeys.putIfAbsent(i, GlobalKey.new),
                stepIndex: i,
                step: steps[i],
                isLast: i == steps.length - 1,
                snapshot: _expandedSteps.contains(i)
                    ? _boardSnapshots[i]
                    : null,
                hardestStrategy: _analysis.hardestStrategy,
                onToggleBoard: () {
                  setState(() {
                    if (!_expandedSteps.remove(i)) _expandedSteps.add(i);
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Expands step [stepIndex] and scrolls it into view.
  ///
  /// Steps are built lazily, so the target may not exist yet. Jump a screen
  /// at a time towards it until it is built, then scroll it into place.
  Future<void> _scrollToStep(int stepIndex) async {
    setState(() => _expandedSteps.add(stepIndex));
    for (var attempt = 0; attempt < 200; attempt++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final target = _stepKeys[stepIndex]?.currentContext;
      if (target != null) {
        if (!target.mounted) return;
        await Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: 0.1,
        );
        return;
      }
      // Steps sit above the bottleneck section that triggers this, so with
      // no step built yet the target is above; otherwise compare indices.
      final built = [
        for (final e in _stepKeys.entries)
          if (e.value.currentContext != null) e.key,
      ];
      final up = built.isEmpty || stepIndex < built.reduce(min);
      final position = _scrollController.position;
      final next =
          (position.pixels + (up ? -1 : 1) * position.viewportDimension * 0.9)
              .clamp(position.minScrollExtent, position.maxScrollExtent);
      if (next == position.pixels) return;
      _scrollController.jumpTo(next);
    }
  }
}

/// Board values and candidates before a step, for the step's board view.
class _BoardSnapshot {
  final List<List<int>> values;
  final List<Set<int>> candidates;

  const _BoardSnapshot(this.values, this.candidates);
}

/// Replays the solve once, recording the board before every step: O(n)
/// overall, where rebuilding each step's board from scratch was O(n^2).
List<_BoardSnapshot> _replaySteps(Puzzle puzzle, List<SolveStep> steps) {
  final board = puzzle.initialBoard.clone();

  // Pre-fill wrong values so the removal step can clear them.
  // The first step may be a wrongValue step with removals — those cells
  // need to be filled with the wrong values before replay begins.
  for (final s in steps) {
    if (s.strategy != StrategyType.wrongValue) break;
    for (final r in s.removals) {
      board.getCell(r.row, r.col).setValue(r.value);
    }
  }
  computeCandidates(board);

  _BoardSnapshot snapshot() => _BoardSnapshot(
    board.toValues(),
    List.generate(81, (i) => board.getCell(i ~/ 9, i % 9).candidates.toSet()),
  );

  final snapshots = <_BoardSnapshot>[];
  for (final s in steps) {
    snapshots.add(snapshot());
    // Apply wrong-value removals (clear filled cells) and recompute
    // candidates so subsequent steps see the correct candidate sets.
    if (s.removals.isNotEmpty) {
      for (final r in s.removals) {
        board.getCell(r.row, r.col).clearValue();
      }
      computeCandidates(board);
    }
    for (final p in s.placements) {
      final cell = board.getCell(p.row, p.col);
      cell.setValue(p.value);
      cell.setCandidates(CandidateSet());
      for (final peer in board.peers(p.row, p.col)) {
        peer.removeCandidate(p.value);
      }
    }
    for (final e in s.eliminations) {
      board.getCell(e.row, e.col).removeCandidate(e.value);
    }
  }
  return snapshots;
}

// ---------------------------------------------------------------------------
// Section card wrapper
// ---------------------------------------------------------------------------

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(title: title),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Strategy Summary
// ---------------------------------------------------------------------------

class _StrategySummarySection extends StatelessWidget {
  final List<StrategyCount> strategyCounts;
  final StrategyType hardestStrategy;
  final int totalSteps;
  final StorageService? storage;
  final SettingsService? settings;

  const _StrategySummarySection({
    required this.strategyCounts,
    required this.hardestStrategy,
    required this.totalSteps,
    this.storage,
    this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return _SectionCard(
      title: 'Strategy Summary',
      child: Column(
        children: [
          for (final sc in strategyCounts)
            _strategyRow(context, sc, colorScheme),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total steps',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                '$totalSteps',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _strategyRow(
    BuildContext context,
    StrategyCount sc,
    ColorScheme colorScheme,
  ) {
    final isHardest = sc.strategy == hardestStrategy;
    final hasGuide = strategyGuides.containsKey(sc.strategy);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: hasGuide
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => StrategyWalkthroughScreen(
                          strategy: sc.strategy,
                          storage: storage,
                          settings: settings,
                        ),
                      ),
                    )
                  : null,
              child: Text(
                sc.strategy.label,
                style: TextStyle(
                  fontSize: 14,
                  color: hasGuide ? colorScheme.primary : colorScheme.onSurface,
                  decoration: hasGuide ? TextDecoration.underline : null,
                  decorationColor: colorScheme.primary,
                  fontWeight: isHardest ? FontWeight.w600 : null,
                ),
              ),
            ),
          ),
          if (isHardest)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(
                Icons.star_rounded,
                size: 16,
                color: colorScheme.primary,
              ),
            ),
          Text(
            '${sc.count}',
            style: TextStyle(
              fontSize: 14,
              color: colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
              fontWeight: isHardest ? FontWeight.w600 : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Difficulty Breakdown
// ---------------------------------------------------------------------------

class _DifficultyBreakdownSection extends StatelessWidget {
  final Difficulty difficulty;
  final DifficultyScoreBreakdown breakdown;

  const _DifficultyBreakdownSection({
    required this.difficulty,
    required this.breakdown,
  });

  static const _thresholds = [0, 12, 30, 55, 85, 130, 200];
  static const _labels = [
    'Beginner',
    'Easy',
    'Medium',
    'Hard',
    'Expert',
    'Master',
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return _SectionCard(
      title: 'Difficulty Breakdown',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Badge + score
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  difficulty.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Score: ${breakdown.totalScore}',
                style: TextStyle(
                  fontSize: 14,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Score bar
          _buildScoreBar(colorScheme),
          const SizedBox(height: 16),
          // Components
          _componentRow(
            'Level floor',
            difficulty.label,
            breakdown.hardestContribution,
            colorScheme,
          ),
          _componentRow(
            'Advanced strategies',
            '${breakdown.advancedTotal} / 4',
            breakdown.advancedContribution,
            colorScheme,
          ),
          _componentRow(
            'Given penalty',
            '36 - ${breakdown.givenCount}',
            breakdown.givenPenalty,
            colorScheme,
          ),
          _componentRow(
            'Step penalty',
            '${breakdown.stepCount} - 30',
            breakdown.stepPenalty,
            colorScheme,
          ),
          // Without this row a capped score looks like a wrong sum.
          if (breakdown.levelCap > 0)
            _componentRow(
              'Level cap',
              '${difficulty.label} max',
              -breakdown.levelCap,
              colorScheme,
            ),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total score',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                '${breakdown.totalScore}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${breakdown.givenCount} givens (${81 - breakdown.givenCount} to solve)',
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreBar(ColorScheme colorScheme) {
    final score = breakdown.totalScore;
    final maxDisplay = 200;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 8,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Stack(
                  children: [
                    // Background segments
                    Row(
                      children: [
                        for (var i = 0; i < _thresholds.length - 1; i++)
                          Expanded(
                            flex: _thresholds[i + 1] - _thresholds[i],
                            child: Container(
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.4 + i * 0.1),
                                border: i < _thresholds.length - 2
                                    ? Border(
                                        right: BorderSide(
                                          color: colorScheme.outlineVariant,
                                          width: 1,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                    // Score indicator
                    Positioned(
                      left:
                          (score.clamp(0, maxDisplay) / maxDisplay) * width - 2,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        width: 4,
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < _labels.length; i++)
              Expanded(
                flex: _thresholds[i + 1] - _thresholds[i],
                child: Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: 8,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _componentRow(
    String label,
    String formula,
    int value,
    ColorScheme colorScheme,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              formula,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              textAlign: TextAlign.end,
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '= $value',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Step card (with collapsible board)
// ---------------------------------------------------------------------------

class _StepCard extends StatelessWidget {
  final int stepIndex;
  final SolveStep step;
  final bool isLast;

  /// The board before this step; null while the board is collapsed.
  final _BoardSnapshot? snapshot;
  final StrategyType hardestStrategy;
  final VoidCallback onToggleBoard;

  const _StepCard({
    super.key,
    required this.stepIndex,
    required this.step,
    required this.isLast,
    required this.snapshot,
    required this.hardestStrategy,
    required this.onToggleBoard,
  });

  bool get isExpanded => snapshot != null;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isHardest = step.strategy == hardestStrategy;
    final hasGuide = strategyGuides.containsKey(step.strategy);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Step number
              SizedBox(
                width: 32,
                child: Text(
                  '${stepIndex + 1}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              // Strategy chip: takes the free width and wraps a long
              // label instead of overflowing on narrow screens.
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: hasGuide
                        ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => StrategyWalkthroughScreen(
                                strategy: step.strategy,
                              ),
                            ),
                          )
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isHardest
                            ? colorScheme.primaryContainer
                            : colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        step.strategy.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isHardest
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Board toggle
              Semantics(
                container: true,
                button: true,
                label: isExpanded
                    ? 'Hide board for step ${stepIndex + 1}'
                    : 'Show board for step ${stepIndex + 1}',
                excludeSemantics: true,
                child: InkWell(
                  onTap: onToggleBoard,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isExpanded
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Description
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Text(
              step.description,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
          // Board (collapsible, computed on demand)
          if (snapshot case final snapshot?)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: _StepBoardView(step: step, snapshot: snapshot),
            ),
          if (!isLast)
            Divider(
              height: 8,
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
        ],
      ),
    );
  }
}

/// Renders the board before [step], with the step's highlights.
class _StepBoardView extends StatelessWidget {
  final SolveStep step;
  final _BoardSnapshot snapshot;

  const _StepBoardView({required this.step, required this.snapshot});

  @override
  Widget build(BuildContext context) {
    // Only show candidates for strategies that work on eliminations
    // (not singles — those are found by scanning, not by reading notes).
    const noCandidateStrategies = {
      StrategyType.hiddenSingle,
      StrategyType.nakedSingle,
      StrategyType.wrongValue,
    };
    final showCandidates = !noCandidateStrategies.contains(step.strategy);
    final candidates = showCandidates
        ? snapshot.candidates
        : List.generate(81, (_) => <int>{});

    // Highlights for the current step.
    final highlightCells = step.involvedCells
        .map((c) => (c.row, c.col))
        .toSet();
    final eliminateCandidates = step.eliminations
        .map((e) => (e.row, e.col, e.value))
        .toSet();
    final placeCells = step.placements
        .map((p) => (p.row, p.col, p.value))
        .toSet();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 400),
        child: AspectRatio(
          aspectRatio: 1,
          child: WalkthroughBoardWidget(
            board: snapshot.values,
            candidates: candidates,
            highlightCells: highlightCells,
            eliminateCandidates: eliminateCandidates,
            placeCells: placeCells,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Solve-Order Heatmap
// ---------------------------------------------------------------------------

class _SolveOrderHeatmapSection extends StatelessWidget {
  final List<int> solveOrder;
  final Puzzle puzzle;

  const _SolveOrderHeatmapSection({
    required this.solveOrder,
    required this.puzzle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final sc = Theme.of(context).extension<SudokuColors>()!;
    final isDark = colorScheme.brightness == Brightness.dark;
    final maxOrder = solveOrder.reduce((a, b) => a > b ? a : b);

    return _SectionCard(
      title: 'Solve Order',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 400),
          child: AspectRatio(
            aspectRatio: 1,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 9,
              ),
              itemCount: 81,
              itemBuilder: (context, index) {
                final row = index ~/ 9;
                final col = index % 9;
                final order = solveOrder[index];
                final isGiven = puzzle.initialBoard.getCell(row, col).isGiven;

                // Background color
                Color bgColor;
                Color textColor;
                if (isGiven) {
                  bgColor = colorScheme.surfaceContainerHighest;
                  textColor = colorScheme.onSurfaceVariant;
                } else if (order > 0) {
                  final t = order / maxOrder; // 0..1
                  // Single-hue gradient: light to dark accent
                  bgColor = isDark
                      ? colorScheme.primary.withValues(alpha: 0.15 + t * 0.55)
                      : colorScheme.primary.withValues(alpha: 0.08 + t * 0.45);
                  textColor = t > 0.6
                      ? (isDark ? colorScheme.onPrimary : Colors.white)
                      : colorScheme.onSurface;
                } else {
                  bgColor = colorScheme.surface;
                  textColor = colorScheme.onSurface;
                }

                // Borders
                final thin = BorderSide(color: sc.gridThin, width: 0.5);
                final thick = BorderSide(color: sc.gridThick, width: 1.5);

                return Container(
                  decoration: BoxDecoration(
                    color: bgColor,
                    border: Border(
                      top: row % 3 == 0 ? thick : thin,
                      left: col % 3 == 0 ? thick : thin,
                      bottom: row == 8 ? thick : BorderSide.none,
                      right: col == 8 ? thick : BorderSide.none,
                    ),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isGiven ? '' : (order > 0 ? '$order' : ''),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: textColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Bottleneck Cells
// ---------------------------------------------------------------------------

class _BottleneckSection extends StatelessWidget {
  final List<BottleneckCell> bottlenecks;
  final void Function(int stepIndex) onTapStep;

  const _BottleneckSection({
    required this.bottlenecks,
    required this.onTapStep,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (bottlenecks.isEmpty) {
      return _SectionCard(
        title: 'Bottleneck Cells',
        child: Text(
          'No advanced bottlenecks - this puzzle uses only basic strategies.',
          style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
        ),
      );
    }

    return _SectionCard(
      title: 'Bottleneck Cells',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cells that required the most advanced techniques:',
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final b in bottlenecks)
                InkWell(
                  onTap: () => onTapStep(b.stepIndex),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'R${b.row + 1}C${b.col + 1} = ${b.value}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          b.strategy.label,
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Player Progress Summary
// ---------------------------------------------------------------------------

class _PlayerProgressSection extends StatelessWidget {
  final int playerFilledCount;
  final int totalToFill;
  final Map<StrategyType, int> hintStrategyCounts;
  final int totalHints;

  const _PlayerProgressSection({
    required this.playerFilledCount,
    required this.totalToFill,
    required this.hintStrategyCounts,
    required this.totalHints,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final pct = totalToFill > 0
        ? (playerFilledCount / totalToFill * 100).round()
        : 0;

    return _SectionCard(
      title: 'Your Progress',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You solved $playerFilledCount of $totalToFill cells ($pct%)',
            style: TextStyle(fontSize: 14, color: colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: totalToFill > 0 ? playerFilledCount / totalToFill : 0,
              minHeight: 6,
              backgroundColor: colorScheme.surfaceContainerHighest,
              color: colorScheme.primary,
            ),
          ),
          if (totalHints > 0) ...[
            const SizedBox(height: 12),
            Text(
              'Hints used: $totalHints',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (hintStrategyCounts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final entry in hintStrategyCounts.entries)
                      Text(
                        '${entry.key.label}: ${entry.value}',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
