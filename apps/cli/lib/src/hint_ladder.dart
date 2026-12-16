import 'package:sudoku_core/sudoku_core.dart';

/// What happened when the player asked for a hint.
enum HintStep {
  /// A new layer is showing.
  shown,

  /// The next layer is still cooling down; see [HintLadder.cooldownRemaining].
  coolingDown,

  /// The next layer is the answer and needs explicit confirmation; call
  /// [HintLadder.revealAnswer] once the player confirms.
  needsConfirmation,

  /// No hint could be found for this board.
  unavailable,
}

/// The three-layer hint progression with the same friction as the app.
///
/// Layer 1 (a nudge) shows straight away. Layer 2 (the strategy) unlocks
/// 10 seconds after the nudge, and layer 3 (the answer) 15 seconds after
/// the strategy and only after the player confirms. The pause is the
/// point: it gives the player time to use what they've just been told.
/// The app's long-presses have no terminal equivalent, so the cooldowns and
/// the confirmation carry the friction on their own here.
class HintLadder {
  static const nudgeCooldown = Duration(seconds: 10);
  static const strategyCooldown = Duration(seconds: 15);

  final HintGenerator _generator;
  final DateTime Function() _now;

  Hint? _hint;
  int _layer = 0;
  DateTime? _shownAt;

  final Map<HintLevel, int> _counts = {};
  final Map<StrategyType, int> _strategyCounts = {};

  HintLadder({
    HintGenerator? generator,
    DateTime Function()? clock,
    Map<HintLevel, int> counts = const {},
    Map<StrategyType, int> strategyCounts = const {},
  }) : _generator = generator ?? HintGenerator(),
       _now = clock ?? DateTime.now {
    _counts.addAll(counts);
    _strategyCounts.addAll(strategyCounts);
  }

  /// The hint being shown, if any.
  Hint? get hint => _hint;

  /// 0 = none, 1 = nudge, 2 = strategy, 3 = answer.
  int get layer => _layer;

  /// Text of the layer currently showing.
  String? get text =>
      _hint == null || _layer == 0 ? null : _hint!.textForLevel(level!);

  HintLevel? get level => _layer == 0 ? null : HintLevel.values[_layer - 1];

  /// Whole seconds until the next layer can be requested (0 if it can now).
  int get cooldownRemaining {
    if (_hint == null || _layer == 0 || _layer >= 3) return 0;
    final cooldown = _layer == 1 ? nudgeCooldown : strategyCooldown;
    final left = cooldown - _now().difference(_shownAt!);
    if (left <= Duration.zero) return 0;
    return (left.inMilliseconds / 1000).ceil();
  }

  /// Hints shown so far, by layer.
  Map<HintLevel, int> get counts => Map.unmodifiable(_counts);

  /// Hints shown so far, by the strategy they pointed at.
  Map<StrategyType, int> get strategyCounts =>
      Map.unmodifiable(_strategyCounts);

  int get total => _counts.values.fold(0, (sum, c) => sum + c);

  /// Asks for the next hint layer for [puzzle].
  ///
  /// Starts a new hint when none is showing or the last one reached the
  /// answer. Strategy hints need full candidates; if the board lacks them,
  /// [fillCandidates] is called (it should record an undoable move) before
  /// looking again.
  HintStep request(Puzzle puzzle, {required void Function() fillCandidates}) {
    if (_hint == null || _layer >= 3) {
      final hint = _find(puzzle, fillCandidates);
      if (hint == null) {
        reset();
        return HintStep.unavailable;
      }
      _hint = hint;
      _layer = 0;
      _advance();
      return HintStep.shown;
    }
    if (cooldownRemaining > 0) return HintStep.coolingDown;
    if (_layer == 2) return HintStep.needsConfirmation;
    _advance();
    return HintStep.shown;
  }

  /// Shows the answer after the player confirmed they want it.
  void revealAnswer() {
    if (_hint == null || _layer != 2 || cooldownRemaining > 0) return;
    _advance();
  }

  /// Forgets the current hint, e.g. because the board changed.
  void reset() {
    _hint = null;
    _layer = 0;
    _shownAt = null;
  }

  /// One line telling the player what `h` will do next.
  String? footer({String key = 'h'}) {
    if (_hint == null || _layer == 0) return null;
    if (_layer >= 3) return 'Press $key for a hint about the next step.';
    final wait = cooldownRemaining;
    if (wait > 0) return 'Keep thinking: more help in ${wait}s.';
    return _layer == 1
        ? 'Press $key to see which strategy applies.'
        : 'Press $key to reveal the answer.';
  }

  void _advance() {
    _layer++;
    _shownAt = _now();
    final level = HintLevel.values[_layer - 1];
    _counts[level] = (_counts[level] ?? 0) + 1;
    final strategy = _hint!.step.strategy;
    _strategyCounts[strategy] = (_strategyCounts[strategy] ?? 0) + 1;
  }

  Hint? _find(Puzzle puzzle, void Function() fillCandidates) {
    HintResult generate() => _generator.generateHint(
      puzzle.board,
      solution: puzzle.solution,
      initialBoard: puzzle.initialBoard,
    );

    switch (generate()) {
      case HintFound(:final hint):
        return hint;
      case HintNeedsCandidates(:final placementHint):
        // The terminal has no "fill candidates?" prompt like the app, so
        // fill them in to find a hint that uses them.
        fillCandidates();
        return switch (generate()) {
          HintFound(:final hint) => hint,
          _ => placementHint,
        };
      case HintNotAvailable():
        return null;
    }
  }
}
