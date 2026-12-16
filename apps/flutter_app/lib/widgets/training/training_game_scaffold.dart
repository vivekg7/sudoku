import 'package:material_ui/material_ui.dart';

import 'round_timer.dart';
import 'training_colors.dart';
import 'training_keys.dart';

/// Widest the portrait (stacked) layout grows on large windows.
const _maxStackedWidth = 560.0;

/// Widest the side-by-side layout grows on large windows.
const _maxSideBySideWidth = 1100.0;

/// Width of the controls column in the side-by-side layout.
const _sideColumnWidth = 380.0;

/// Shared frame for every training game screen.
///
/// It owns what all six games have in common: the app bar with a close
/// button, the score row, the countdown bar, keyboard input, the layout
/// (board above controls on tall windows, side by side on wide ones) and
/// leaving a run. While [runInProgress] is true, leaving — the close button,
/// system back, a back swipe or Escape — first asks for confirmation and
/// pauses [timer] while it asks.
class TrainingGameScaffold extends StatefulWidget {
  final String title;

  /// Main status text, e.g. "Score: 4".
  final String status;

  /// Secondary status text, e.g. "Best: 12".
  final String? best;

  /// The run's clock; paused while the leave dialog is open.
  final RoundTimer? timer;

  /// Whether to draw [timer]'s countdown bar.
  final bool showTimerBar;

  /// Whether leaving now would abandon a run.
  final bool runInProgress;

  /// Instruction for the current round, shown above the board.
  final Widget? prompt;

  /// The play area: a board, a house or a guess list.
  final Widget board;

  /// Input below (or beside) the board: a number pad or answer buttons.
  final Widget? controls;

  /// Keyboard input; see [TrainingKeyboard].
  final TrainingKeyHandler? onKey;

  /// Called for taps on empty space, e.g. to clear a selection.
  final VoidCallback? onBackgroundTap;

  const TrainingGameScaffold({
    super.key,
    required this.title,
    required this.status,
    this.best,
    this.timer,
    this.showTimerBar = true,
    required this.runInProgress,
    this.prompt,
    required this.board,
    this.controls,
    this.onKey,
    this.onBackgroundTap,
  });

  @override
  State<TrainingGameScaffold> createState() => _TrainingGameScaffoldState();
}

class _TrainingGameScaffoldState extends State<TrainingGameScaffold>
    with WidgetsBindingObserver {
  bool _confirming = false;

  /// Whether this scaffold paused [TrainingGameScaffold.timer] because the
  /// app left the foreground, so only that pause is undone on return.
  bool _pausedInBackground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // A timed round must not run out while the player is in another app (or,
  // on desktop, another window), the same as the main game's clock.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final timer = widget.timer;
    if (timer == null) return;
    if (state == AppLifecycleState.resumed) {
      if (_pausedInBackground && !_confirming) timer.resume();
      _pausedInBackground = false;
    } else if (widget.runInProgress && !timer.isPaused) {
      timer.pause();
      _pausedInBackground = true;
    }
  }

  Future<void> _confirmLeave() async {
    if (_confirming) return;
    _confirming = true;
    final timer = widget.timer;
    timer?.pause();
    final leave = await showLeaveRunDialog(
      context,
      timed: widget.showTimerBar && timer != null,
    );
    _confirming = false;
    if (!mounted) return;
    if (leave) {
      timer?.finish();
      Navigator.of(context).pop();
    } else {
      timer?.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = [
      _StatusRow(status: widget.status, best: widget.best),
      if (widget.showTimerBar && widget.timer != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TrainingTimerBar(progress: widget.timer!.progress),
        ),
      const SizedBox(height: 12),
    ];

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide =
            constraints.maxWidth >= 600 &&
            constraints.maxWidth > constraints.maxHeight * 1.2;
        if (sideBySide) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxSideBySideWidth),
              child: Column(
                children: [
                  ...header,
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: Center(child: widget.board)),
                        SizedBox(
                          width: _sideColumnWidth,
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (widget.prompt != null)
                                    _PromptPadding(child: widget.prompt!),
                                  const SizedBox(height: 16),
                                  ?widget.controls,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxStackedWidth),
            child: Column(
              children: [
                ...header,
                if (widget.prompt != null)
                  _PromptPadding(child: widget.prompt!),
                const SizedBox(height: 8),
                Expanded(
                  child: widget.controls == null
                      ? Center(child: widget.board)
                      : _BoardOverControls(
                          board: widget.board,
                          controls: widget.controls!,
                        ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );

    return PopScope<Object?>(
      canPop: !widget.runInProgress,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: TrainingKeyboard(
        onKey: widget.onKey,
        onEscape: () => Navigator.of(context).maybePop(),
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Leave',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          body: SafeArea(
            child: widget.onBackgroundTap == null
                ? body
                : GestureDetector(
                    onTap: widget.onBackgroundTap,
                    behavior: HitTestBehavior.translucent,
                    child: body,
                  ),
          ),
        ),
      ),
    );
  }
}

/// The stacked layout's play area: [controls] at the bottom at their
/// natural height, the board centred in the rest.
///
/// With large text the controls can outgrow a short window. They are capped
/// at half the height and scroll beyond it, so the board always keeps at
/// least half instead of the layout overflowing.
class _BoardOverControls extends StatelessWidget {
  final Widget board;
  final Widget controls;

  const _BoardOverControls({required this.board, required this.controls});

  @override
  Widget build(BuildContext context) {
    return CustomMultiChildLayout(
      delegate: _BoardOverControlsLayout(),
      children: [
        LayoutId(
          id: _Slot.board,
          child: Center(child: board),
        ),
        LayoutId(
          id: _Slot.controls,
          child: SingleChildScrollView(child: controls),
        ),
      ],
    );
  }
}

enum _Slot { board, controls }

class _BoardOverControlsLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final controls = layoutChild(
      _Slot.controls,
      BoxConstraints(maxWidth: size.width, maxHeight: size.height / 2),
    );
    final boardHeight = size.height - controls.height;
    layoutChild(
      _Slot.board,
      BoxConstraints.tight(Size(size.width, boardHeight)),
    );
    positionChild(_Slot.board, Offset.zero);
    positionChild(
      _Slot.controls,
      Offset((size.width - controls.width) / 2, boardHeight),
    );
  }

  @override
  bool shouldRelayout(_BoardOverControlsLayout oldDelegate) => false;
}

/// Asks whether to abandon the current run. Resolves to true to leave.
Future<bool> showLeaveRunDialog(
  BuildContext context, {
  required bool timed,
}) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Leave this run?'),
      content: Text(
        timed
            ? 'The clock is paused. If you leave now, this run won\'t be '
                  'saved.'
            : 'If you leave now, this run won\'t be saved.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep playing'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Leave'),
        ),
      ],
    ),
  );
  return leave ?? false;
}

class _PromptPadding extends StatelessWidget {
  final Widget child;

  const _PromptPadding({required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        child: child,
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final String status;
  final String? best;

  const _StatusRow({required this.status, this.best});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              status,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
          ),
          if (best != null)
            Text(
              best!,
              style: TextStyle(
                fontSize: 16,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// The countdown bar: full at the start of a round, empty when time is up,
/// shifting from the primary colour through the warning colour to the error
/// colour in the last half.
class TrainingTimerBar extends StatelessWidget {
  /// 0 at the start of the round, 1 when time is up.
  final Animation<double> progress;

  const TrainingTimerBar({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final remaining = 1.0 - progress.value;
        final Color barColor;
        if (remaining > 0.5) {
          barColor = colorScheme.primary;
        } else if (remaining > 0.25) {
          barColor = Color.lerp(
            colors.warning,
            colorScheme.primary,
            (remaining - 0.25) / 0.25,
          )!;
        } else {
          barColor = Color.lerp(
            colors.error,
            colors.warning,
            remaining / 0.25,
          )!;
        }
        return Semantics(
          label: 'Time left',
          value: '${(remaining * 100).round()}%',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: remaining,
              minHeight: 8,
              backgroundColor: colorScheme.surfaceContainerHighest,
              color: barColor,
            ),
          ),
        );
      },
    );
  }
}

/// Shown in the board slot while a challenge is being generated, or when
/// generation gave up.
class TrainingLoading extends StatelessWidget {
  /// Set once generation failed; offers to try again.
  final VoidCallback? onRetry;

  const TrainingLoading({super.key, this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (onRetry == null) {
      return const CircularProgressIndicator(
        semanticsLabel: 'Preparing the next challenge',
      );
    }
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Couldn\'t build a challenge this time.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
