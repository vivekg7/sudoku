import 'dart:async';

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../services/storage_service.dart';
import '../state/game_state.dart';
import '../widgets/board_widget.dart';
import '../widgets/confirm_sheet.dart';
import '../widgets/hint_panel.dart';
import '../widgets/number_pad.dart';
import '../widgets/quote_banner.dart';
import '../widgets/share_puzzle_sheet.dart';
import '../widgets/solved_dialog.dart';
import 'analysis_screen.dart';

class GameScreen extends StatefulWidget {
  final Difficulty difficulty;
  final StorageService storage;
  final SettingsService settings;
  final PuzzleEntry? resumeEntry;

  /// Plays strategy practice: every new puzzle needs this strategy (see
  /// [PracticeGenerator]), and [difficulty] is ignored. A resumed practice
  /// puzzle carries its strategy itself.
  final StrategyType? practiceStrategy;

  const GameScreen({
    super.key,
    required this.difficulty,
    required this.storage,
    required this.settings,
    this.resumeEntry,
    this.practiceStrategy,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  /// Width from which the board and the controls sit side by side, provided
  /// the window is also clearly wider than tall.
  static const double _sideBySideMinWidth = 600;

  /// How long H must be held to take a hint, same as the Hint button.
  static const Duration _hintHoldDuration = Duration(milliseconds: 1500);

  /// Clock hold token while the app is not in the foreground.
  static const Object _backgroundHold = #background;

  late final GameState _gameState;
  final FocusNode _focusNode = FocusNode(debugLabel: 'GameScreen');
  late final AnimationController _hintKeyHold;
  String? _puzzleEntryId;

  /// How long play must pause before progress is saved. Saving after moves,
  /// not only on leaving, keeps the last moves when Android recreates the
  /// app (a contrast or wallpaper change) or the app is killed before a
  /// save started on pause could finish.
  static const Duration _autosaveDelay = Duration(seconds: 1);
  Timer? _autosave;

  /// Undo/redo depth at the last change: any move, undo or redo changes it,
  /// while selecting a cell does not.
  (int, int)? _historyMark;
  bool _celebrating = false;
  bool _analysisLoading = false;

  /// The strategy being practised, if this is strategy practice.
  late final StrategyType? _practice =
      widget.practiceStrategy ?? widget.resumeEntry?.puzzle.practiceStrategy;

  /// Puzzles checked so far while looking for a practice puzzle.
  final ValueNotifier<int> _practiceTried = ValueNotifier(0);

  /// The longest a practice search runs before giving up. Every strategy
  /// that can be practised is found in a few seconds on a phone; this only
  /// bounds the unexpected.
  static const Duration _practiceSearchLimit = Duration(minutes: 2);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hintKeyHold = AnimationController(vsync: this, duration: _hintHoldDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _onHintKeyHoldComplete();
      });
    _gameState = GameState(
      puzzleSource: _practice == null ? null : (_) => _findPracticePuzzle(),
    );
    _gameState.maxHintLayer = widget.settings.hintLimit.maxLayer;
    _gameState.notesEnabled = widget.settings.notesEnabled;
    _gameState.assistToggles = widget.settings.assistToggles;

    if (widget.resumeEntry != null) {
      _puzzleEntryId = widget.resumeEntry!.id;
      _gameState.resumePuzzle(
        widget.resumeEntry!.puzzle,
        elapsedSeconds: widget.resumeEntry!.elapsedSeconds,
        hintsByLevel: widget.resumeEntry!.hintsByLevel,
        hintsByStrategy: widget.resumeEntry!.hintsByStrategy,
        mistakeCount: widget.resumeEntry!.mistakeCount,
      );
    } else {
      _gameState.newGame(widget.difficulty);
    }
    // After the first load: that notifies during initState, before the
    // screen is in the tree.
    _gameState.addListener(_ensureKeyboardFocus);
    _gameState.addListener(_autosaveOnMove);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autosave?.cancel();
    _gameState.removeListener(_autosaveOnMove);
    _gameState.removeListener(_ensureKeyboardFocus);
    _gameState.dispose();
    _practiceTried.dispose();
    _hintKeyHold.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Time spent outside the app is not solve time. Hold the clock quietly
    // instead of pausing, so the player comes back to the board, not to
    // the pause screen.
    if (state == AppLifecycleState.resumed) {
      _gameState.releaseClock(_backgroundHold);
    } else {
      _gameState.holdClock(_backgroundHold);
      _saveCurrentPuzzle();
    }
  }

  /// Searches in the background, a short batch at a time, for a puzzle
  /// that needs [_practice], counting the puzzles tried for the loading
  /// view. Returns null if the screen closed or the search ran too long.
  Future<Puzzle?> _findPracticePuzzle() async {
    final strategy = _practice!;
    // Bundled strategies pick from a fixed set: avoid repeating one.
    final exclude = PracticeGenerator.bundledStrategies.contains(strategy)
        ? {
            for (final game in widget.storage.stats.games) game.puzzleId,
            for (final entry in widget.storage.puzzles.entries)
              entry.puzzle.initialBoard.toFlatString(),
          }.nonNulls.toSet()
        : const <String>{};
    _practiceTried.value = 0;
    final watch = Stopwatch()..start();
    while (mounted && watch.elapsed < _practiceSearchLimit) {
      final result = await compute(_practiceSearch, (
        strategy: strategy,
        exclude: exclude,
      ));
      if (!mounted) return null;
      if (result.puzzle != null) return result.puzzle;
      _practiceTried.value += result.tried;
    }
    return null;
  }

  static PracticeSearch _practiceSearch(
    ({StrategyType strategy, Set<String> exclude}) args,
  ) => PracticeGenerator().search(args.strategy, exclude: args.exclude);

  void _autosaveOnMove() {
    final history = _gameState.puzzle?.history;
    if (history == null) return;
    final mark = (history.undoCount, history.redoCount);
    final previous = _historyMark;
    _historyMark = mark;
    // The first mark is the loaded game, not a move.
    if (previous == null || previous == mark) return;
    _autosave?.cancel();
    _autosave = Timer(_autosaveDelay, _saveCurrentPuzzle);
  }

  /// Takes keyboard focus back if nothing inside the game screen has it,
  /// e.g. after the widget that held it was removed. Focus inside the
  /// screen is left alone: key events bubble up to [_onKeyEvent] anyway.
  void _ensureKeyboardFocus() {
    if (!mounted || _focusNode.hasFocus) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _focusNode.requestFocus();
  }

  /// Save the current puzzle for later resumption. The storage keeps the
  /// entry's bookmark and stores a snapshot, so this is safe to call often.
  Future<void> _saveCurrentPuzzle() async {
    final puzzle = _gameState.puzzle;
    if (puzzle == null || puzzle.isSolved) return;

    _puzzleEntryId ??= DateTime.now().millisecondsSinceEpoch.toString();
    await widget.storage.savePuzzle(
      PuzzleEntry(
        id: _puzzleEntryId!,
        puzzle: puzzle,
        elapsedSeconds: _gameState.elapsedSeconds,
        hintsByLevel: _gameState.hintCounts,
        hintsByStrategy: _gameState.hintStrategyCounts,
        mistakeCount: _gameState.mistakeCount,
      ),
    );
  }

  /// Record game stats on completion.
  Future<void> _recordStats() async {
    if (_gameState.puzzle == null) return;
    await widget.storage.recordGame(
      _gameState.toGameStats(
        showTimer: widget.settings.showTimer,
        boardLayout: widget.settings.boardLayout.name,
      ),
    );
    // A plain save is no longer resumable; a bookmark is reset for replay.
    if (_puzzleEntryId != null) {
      await widget.storage.finishPuzzle(_puzzleEntryId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _saveCurrentPuzzle();
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        // Only for hardware-keyboard shortcuts: as a screen-reader node it
        // covered the whole screen and swallowed the board's label.
        includeSemantics: false,
        onKeyEvent: _onKeyEvent,
        child: ListenableBuilder(
          listenable: _gameState,
          builder: (context, _) {
            _checkSolved();

            return Scaffold(
              appBar: AppBar(
                title: _title(),
                actions: [
                  if (_gameState.puzzle != null) ...[
                    if (widget.settings.assistToggles.showConflicts &&
                        _gameState.mistakeCount > 0)
                      _mistakeDisplay(),
                    if (widget.settings.showTimer) ...[
                      _timerDisplay(),
                      _pauseButton(),
                    ],
                    _analysisButton(),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
              body: _gameState.error != null
                  ? _errorView()
                  : _gameState.puzzle == null
                  ? _loadingView()
                  : _gameState.isPaused
                  ? _pausedView()
                  : _gameView(),
            );
          },
        ),
      ),
    );
  }

  /// The difficulty, or for practice the strategy over a small "Practice"
  /// line.
  Widget _title() {
    final puzzle = _gameState.puzzle;
    final practice = _practice;
    if (practice == null) return Text(puzzle?.difficulty.label ?? '');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(practice.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(
          'Practice · ${practice.tier.label}',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _loadingView() {
    final practice = _practice;
    if (practice == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              'Finding a puzzle that needs ${practice.label}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder<int>(
              valueListenable: _practiceTried,
              builder: (context, tried, _) => Text(
                tried == 0 ? '' : 'Checked $tried puzzles',
                style: TextStyle(fontSize: 13, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mistakeDisplay() {
    final colorScheme = Theme.of(context).colorScheme;
    final count = _gameState.mistakeCount;
    return Semantics(
      label: count == 1 ? '1 mistake' : '$count mistakes',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.close_rounded, size: 14, color: colorScheme.error),
              const SizedBox(width: 2),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.error,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The running time. Only this text listens to the per-second clock, so
  /// the tick does not rebuild the rest of the screen.
  Widget _timerDisplay() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Center(
        child: ValueListenableBuilder<int>(
          valueListenable: _gameState.clock,
          builder: (context, seconds, _) => Text(
            GameState.formatGameTime(seconds),
            semanticsLabel: 'Time ${GameState.formatGameTime(seconds)}',
            style: const TextStyle(
              fontSize: 16,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorView() {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              _gameState.error!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: colorScheme.onSurface),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _gameState.newGame(widget.difficulty),
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _analysisButton() {
    if (_analysisLoading) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    return IconButton(
      icon: const Icon(Icons.analytics_outlined),
      onPressed: () {
        if (_gameState.puzzle == null) return;
        if (_gameState.isSolved) {
          _openAnalysis();
        } else {
          _showAnalysisConfirmation();
        }
      },
      tooltip: 'Analyze',
    );
  }

  Future<void> _showAnalysisConfirmation() async {
    final confirmed = await _gameState.whileClockHeld(
      () => showConfirmSheet(
        context: context,
        icon: Icons.analytics_outlined,
        title: 'Analyze this puzzle?',
        message:
            'This will reveal the complete solution and end your '
            'solve attempt. You won\'t be able to continue playing '
            'this puzzle.',
        confirmLabel: 'Analyze',
      ),
    );
    if (!confirmed || !mounted) return;
    _gameState.analyzePuzzle();
    // Also finishes the saved entry (see _recordStats). The puzzle is now
    // solved, so nothing else writes this entry; let the save run alongside
    // computing the analysis.
    unawaited(_recordStats());
    await _openAnalysis();
  }

  /// Computes the analysis in the background, then opens it.
  Future<void> _openAnalysis() async {
    final puzzle = _gameState.puzzle;
    if (puzzle == null || _analysisLoading) return;

    setState(() => _analysisLoading = true);
    PuzzleAnalysis analysis;
    try {
      analysis = await _gameState.computeAnalysis();
    } catch (e) {
      if (!mounted) return;
      setState(() => _analysisLoading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Analysis failed: $e')));
      return;
    }
    if (!mounted) return;
    setState(() => _analysisLoading = false);

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalysisScreen(
          analysis: analysis,
          puzzle: puzzle,
          playerFilledCount: _gameState.playerFilledCount,
          hintStrategyCounts: _gameState.hintStrategyCounts,
          totalHints: _gameState.totalHints,
          storage: widget.storage,
          settings: widget.settings,
        ),
      ),
    );
  }

  Widget _pauseButton() {
    return IconButton(
      icon: Icon(_gameState.isPaused ? Icons.play_arrow : Icons.pause),
      onPressed: _gameState.togglePause,
      tooltip: _gameState.isPaused ? 'Resume' : 'Pause',
    );
  }

  Widget _pausedView() {
    final colorScheme = Theme.of(context).colorScheme;
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.pause_circle_outline,
          size: 64,
          color: colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          'Paused',
          style: TextStyle(fontSize: 24, color: colorScheme.onSurface),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _gameState.togglePause,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Resume'),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: () {
            if (_gameState.puzzle != null) {
              showSharePuzzleSheet(
                context: context,
                puzzle: _gameState.puzzle!,
              );
            }
          },
          icon: const Icon(Icons.share_outlined, size: 18),
          label: const Text('Share'),
        ),
      ],
    );

    if (!widget.settings.animationsEnabled) return Center(child: content);

    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.scale(scale: 0.9 + 0.1 * t, child: child),
        ),
        child: content,
      ),
    );
  }

  Widget _gameView() {
    return SafeArea(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _gameState.deselect,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide =
                constraints.maxWidth >= _sideBySideMinWidth &&
                constraints.maxWidth > constraints.maxHeight * 1.2;
            return sideBySide
                ? _sideBySideLayout(constraints)
                : _stackedLayout(constraints);
          },
        ),
      ),
    );
  }

  /// Portrait: board on top, controls underneath.
  Widget _stackedLayout(BoxConstraints constraints) {
    // Phones keep the phone pad; a portrait tablet grows the pad and lets
    // the board use more of the width instead of floating in empty space.
    final padScale = ((constraints.maxWidth - 24) / 400).clamp(1.0, 1.25);
    return Column(
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 500 * padScale * 1.2),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _buildBoardArea(),
              ),
            ),
          ),
        ),
        ..._controls(padScale: padScale),
      ],
    );
  }

  /// Landscape and wide windows: the board fills the height on the left,
  /// the controls sit in a column on the right.
  Widget _sideBySideLayout(BoxConstraints constraints) {
    final panelWidth = (constraints.maxWidth * 0.4).clamp(300.0, 520.0);
    // Phone-sized keys fill a 400-wide pad; grow them with a wider panel.
    final padScale = ((panelWidth - 24) / 400).clamp(1.0, 1.25);
    return Row(
      children: [
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _buildBoardArea(),
            ),
          ),
        ),
        SizedBox(
          width: panelWidth,
          child: LayoutBuilder(
            builder: (context, panel) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: panel.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: _controls(padScale: padScale),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Quote, hint panel and number pad, shared by both layouts.
  List<Widget> _controls({double padScale = 1.0}) {
    final animate = widget.settings.animationsEnabled;
    final hintPanel = HintPanel(
      gameState: _gameState,
      animationsEnabled: animate,
      onRequestAnswer: _showAnswerConfirmation,
      keyboardHoldProgress: _hintKeyHold,
    );
    return [
      if (widget.settings.quotesEnabled)
        QuoteBanner(quoteId: _gameState.puzzle?.quoteId),
      // A zero-duration AnimatedSize finishes its animation inside layout
      // and trips "mutated in its own performLayout", so skip it entirely
      // when animations are off.
      if (animate)
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          clipBehavior: Clip.hardEdge,
          child: hintPanel,
        )
      else
        hintPanel,
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: NumberPad(
          gameState: _gameState,
          boardLayout: widget.settings.boardLayout,
          assistToggles: widget.settings.assistToggles,
          animationsEnabled: widget.settings.animationsEnabled,
          keyboardHoldProgress: _hintKeyHold,
          scale: padScale,
        ),
      ),
    ];
  }

  Widget _buildBoardArea() {
    final animate = widget.settings.animationsEnabled;

    Widget board = BoardWidget(
      gameState: _gameState,
      boardLayout: widget.settings.boardLayout,
      animationsEnabled: animate,
    );

    if (!animate) return board;

    // Board reveal: fade in when a new puzzle loads.
    board = TweenAnimationBuilder<double>(
      key: ValueKey(_gameState.puzzle!.initialBoard.toFlatString()),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: board,
    );

    // Celebration: scale pulse + accent overlay when solved.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: _celebrating ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOut,
      builder: (context, t, child) {
        if (t < 0.001) return child!;
        // Parabolic curve: peaks at t=0.5, zero at t=0 and t=1.
        final p = 4 * t * (1 - t);
        return Transform.scale(
          scale: 1.0 + 0.015 * p,
          child: Stack(
            children: [
              child!,
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.12 * p),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
      child: board,
    );
  }

  // -- Keyboard --

  /// Handles keys for the whole screen, paused or not. Keys the game uses
  /// are marked handled so they do not also move focus or trigger other
  /// shortcuts; everything else bubbles on.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyH) return _onHintKey(event);
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (_gameState.puzzle == null) return KeyEventResult.ignored;

    final keyboard = HardwareKeyboard.instance;
    final shortcutModifier =
        keyboard.isControlPressed || keyboard.isMetaPressed;

    // Paused: the board is hidden, so only resuming makes sense.
    if (_gameState.isPaused) {
      if (event is KeyDownEvent &&
          (key == LogicalKeyboardKey.space ||
              key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter)) {
        _gameState.togglePause();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    final digit = _digitFor(key);
    if (digit != null && !shortcutModifier) {
      _gameState.enterValue(digit);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _gameState.moveSelection(-1, 0);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _gameState.moveSelection(1, 0);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _gameState.moveSelection(0, -1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _gameState.moveSelection(0, 1);
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      _gameState.clearCell();
    } else if (key == LogicalKeyboardKey.escape) {
      _gameState.deselect();
    } else if (key == LogicalKeyboardKey.keyP ||
        key == LogicalKeyboardKey.keyN) {
      _gameState.togglePencilMode();
    } else if (key == LogicalKeyboardKey.keyC && !shortcutModifier) {
      _gameState.toggleColorMode();
    } else if (key == LogicalKeyboardKey.keyZ && shortcutModifier) {
      if (keyboard.isShiftPressed) {
        _gameState.redo();
      } else {
        _gameState.undo();
      }
    } else if (key == LogicalKeyboardKey.keyY && shortcutModifier) {
      _gameState.redo();
    } else if (key == LogicalKeyboardKey.space && event is KeyDownEvent) {
      _gameState.togglePause();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  static int? _digitFor(LogicalKeyboardKey key) {
    final id = key.keyId;
    if (id >= LogicalKeyboardKey.digit1.keyId &&
        id <= LogicalKeyboardKey.digit9.keyId) {
      return id - LogicalKeyboardKey.digit0.keyId;
    }
    if (id >= LogicalKeyboardKey.numpad1.keyId &&
        id <= LogicalKeyboardKey.numpad9.keyId) {
      return id - LogicalKeyboardKey.numpad0.keyId;
    }
    return null;
  }

  /// Hold H for the same 1.5 s as the Hint button to take the next hint
  /// layer. Releasing early cancels, so the keyboard keeps the friction.
  KeyEventResult _onHintKey(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (_canAdvanceHint) _hintKeyHold.forward(from: 0);
    } else if (event is KeyUpEvent) {
      if (_hintKeyHold.isAnimating) _hintKeyHold.reset();
    }
    return KeyEventResult.handled;
  }

  /// Whether a hint action is available right now: a new hint, or the next
  /// layer once its cooldown has passed.
  bool get _canAdvanceHint {
    final gs = _gameState;
    if (!gs.isPlaying || gs.isPaused || gs.maxHintLayer <= 0) return false;
    if (gs.isHintLoading || gs.showCandidatePrompt) return false;
    if (gs.currentHint == null || gs.hintLayer >= gs.maxHintLayer) return true;
    return gs.hintCooldownRemaining == 0;
  }

  void _onHintKeyHoldComplete() {
    _hintKeyHold.reset();
    if (!_canAdvanceHint) return;
    HapticFeedback.mediumImpact();
    final gs = _gameState;
    final startsNewHint =
        gs.currentHint == null || gs.hintLayer >= gs.maxHintLayer;
    if (!startsNewHint && gs.nextHintIsAnswer) {
      _showAnswerConfirmation();
    } else {
      gs.requestHint();
    }
  }

  Future<void> _showAnswerConfirmation() async {
    final confirmed = await _gameState.whileClockHeld(
      () => showConfirmSheet(
        context: context,
        icon: Icons.visibility_outlined,
        title: 'Reveal the answer?',
        message: 'This will show you exactly where to place the digit.',
        cancelLabel: 'Keep trying',
        confirmLabel: 'Show answer',
      ),
    );
    if (confirmed && mounted) await _gameState.requestHint();
  }

  void _checkSolved() {
    // Skip if puzzle was completed via analysis, not by the player.
    if (_gameState.puzzle?.completionType == CompletionType.analyzed) return;
    if (_gameState.isSolved && !_gameState.isSolvedNotified) {
      _gameState.markSolvedNotified();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _recordStats();
        if (widget.settings.animationsEnabled) {
          setState(() => _celebrating = true);
          Future.delayed(const Duration(milliseconds: 700), () {
            if (mounted) {
              setState(() => _celebrating = false);
              _showSolvedDialog();
            }
          });
        } else {
          _showSolvedDialog();
        }
      });
    }
  }

  void _showSolvedDialog() {
    final practice = _practice;
    showSolvedDialog(
      context: context,
      difficulty: practice == null
          ? _gameState.puzzle!.difficulty.label
          : '${practice.label} practice',
      time: _gameState.formattedTime,
      hints: _gameState.totalHints,
      animationsEnabled: widget.settings.animationsEnabled,
      onHome: () => Navigator.of(context).pop(),
      onAnalysis: _openAnalysis,
      onNewGame: () {
        _puzzleEntryId = null;
        _gameState.newGame(widget.difficulty);
      },
    );
  }
}
