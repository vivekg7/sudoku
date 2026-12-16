import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/round_timer.dart';
import '../../widgets/training/training_board.dart';
import '../../widgets/training/training_colors.dart';
import '../../widgets/training/training_game_scaffold.dart';
import '../../widgets/training/training_keypad.dart';
import '../../widgets/training/training_keys.dart';
import 'candidate_killer_results_screen.dart';
import 'challenges/candidate_killer_challenge.dart';
import 'challenges/challenge_support.dart';
import 'training_rounds.dart';
import 'training_run.dart';

Future<KillerChallenge?> _generateInBackground(KillerRequest request) =>
    generateInBackground(generateKillerChallenge, request);

class CandidateKillerScreen extends StatefulWidget {
  final CandidateKillerMode mode;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  /// Builds challenges; defaults to a background isolate.
  final ChallengeGenerator<KillerRequest, KillerChallenge> generator;

  const CandidateKillerScreen({
    super.key,
    required this.mode,
    required this.settings,
    required this.trainingStorage,
    this.generator = _generateInBackground,
  });

  @override
  State<CandidateKillerScreen> createState() => _CandidateKillerScreenState();
}

class _CandidateKillerScreenState extends State<CandidateKillerScreen>
    with
        SingleTickerProviderStateMixin,
        TrainingRounds<CandidateKillerScreen, KillerRequest, KillerChallenge> {
  @override
  late final RoundTimer timer = RoundTimer(
    vsync: this,
    onExpired: () => _endGame(timedOut: true),
  );
  late final int? _bestStreak = widget.trainingStorage
      .getBest(TrainingStorageService.candidateKillerKey(widget.mode))
      ?.streak;
  int _score = 0;
  bool _gameOver = false;

  /// The player's eliminations as (row, col, digit).
  final Set<(int, int, int)> _marked = {};

  /// Number-first input: the digit armed for tapping into cells.
  int? _activeNumber;

  /// Cell-first input: the cell digits are struck from.
  (int, int)? _selectedCell;

  /// After a partly right answer: the eliminations the player missed, shown
  /// until they tap Continue.
  Set<(int, int, int)>? _missed;

  // Variety: the last three strategies asked, and how often each came up.
  List<StrategyType> _recent = const [];
  Map<StrategyType, int> _counts = const {};

  /// Each round's (strategy, eliminations found, eliminations in total).
  final List<(StrategyType, int, int)> _roundHistory = [];

  @override
  bool get runOver => _gameOver;

  @override
  int get roundTimeMs => widget.mode.timeForRound(_score);

  @override
  ChallengeGenerator<KillerRequest, KillerChallenge> get generator =>
      widget.generator;

  @override
  KillerRequest requestAfter(KillerChallenge? shown) {
    final next = shown == null
        ? (recent: _recent, counts: _counts)
        : recordStrategy(_recent, _counts, shown.step.strategy);
    return (
      mode: widget.mode,
      recent: next.recent,
      counts: next.counts,
      seed: null,
    );
  }

  @override
  void resetRoundInput() {
    _marked.clear();
    _activeNumber = null;
    _selectedCell = null;
    _missed = null;
  }

  @override
  void initState() {
    super.initState();
    startRounds();
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }

  bool get _acceptsInput =>
      !_gameOver && !loading && challenge != null && _missed == null;

  void _clearSelection() {
    if (_activeNumber == null && _selectedCell == null) return;
    setState(() {
      _activeNumber = null;
      _selectedCell = null;
    });
  }

  bool _canMark(int row, int col) =>
      challenge!.candidates[row * 9 + col].isNotEmpty;

  /// Toggles [digit] as eliminated in ([row], [col]), if it's a candidate
  /// there.
  void _toggle(int row, int col, int digit) {
    if (!challenge!.candidates[row * 9 + col].contains(digit)) return;
    setState(() {
      final mark = (row, col, digit);
      if (!_marked.remove(mark)) _marked.add(mark);
    });
  }

  void _onCellTap(int row, int col) {
    if (!_acceptsInput) return;
    if (!_canMark(row, col)) {
      _clearSelection();
      return;
    }
    if (_activeNumber != null) {
      _toggle(row, col, _activeNumber!);
    } else {
      final pos = (row, col);
      setState(() => _selectedCell = _selectedCell == pos ? null : pos);
    }
  }

  void _onNumberTap(int value) {
    if (!_acceptsInput) return;
    final selected = _selectedCell;
    if (selected != null) {
      _toggle(selected.$1, selected.$2, value);
    } else {
      setState(() => _activeNumber = _activeNumber == value ? null : value);
    }
  }

  void _onSubmit() {
    if (!_acceptsInput || _marked.isEmpty) return;
    final current = challenge!;
    final correct = current.eliminations;
    final strategy = current.step.strategy;

    if (!correct.containsAll(_marked)) {
      // A candidate that can't be eliminated: the run is over.
      _roundHistory.add((
        strategy,
        _marked.where(correct.contains).length,
        correct.length,
      ));
      _endGame(timedOut: false);
      return;
    }

    // Every mark is right; a partial answer still scores.
    final next = recordStrategy(_recent, _counts, strategy);
    _recent = next.recent;
    _counts = next.counts;
    _roundHistory.add((strategy, _marked.length, correct.length));
    _score++;

    if (_marked.length == correct.length) {
      showNextChallenge();
    } else {
      timer.hold();
      setState(() => _missed = correct.difference(_marked));
    }
  }

  /// Leaves the review of a partial answer for the next round.
  void _continue() {
    setState(() => _missed = null);
    showNextChallenge();
  }

  Future<void> _endGame({required bool timedOut}) async {
    if (_gameOver) return;
    timer.finish();
    setState(() => _gameOver = true);

    final score = TrainingScore(
      streak: _score,
      totalTimeMs: timer.elapsedMs,
      playedAt: DateTime.now(),
    );
    final rank = await recordTrainingRun(
      widget.trainingStorage,
      key: TrainingStorageService.candidateKillerKey(widget.mode),
      score: score,
      ranked: _score > 0,
    );

    if (!mounted) return;
    final current = challenge!;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => CandidateKillerResultsScreen(
          score: score,
          rank: rank,
          mode: widget.mode,
          timedOut: timedOut,
          challenge: current,
          markedEliminations: {..._marked},
          correctEliminations: current.eliminations,
          roundHistory: [..._roundHistory],
          settings: widget.settings,
          trainingStorage: widget.trainingStorage,
        ),
      ),
    );
  }

  bool _onKey(LogicalKeyboardKey key) {
    if (_missed != null) {
      if (!isConfirmKey(key) && key != LogicalKeyboardKey.space) return false;
      _continue();
      return true;
    }
    if (!_acceptsInput) return false;
    final digit = digitForKey(key);
    if (digit != null && digit > 0) {
      _onNumberTap(digit);
      return true;
    }
    final delta = arrowDelta(key);
    if (delta != null) {
      setState(() {
        _activeNumber = null;
        _selectedCell = moveBoardCursor(
          _selectedCell,
          delta,
          selectable: _canMark,
        );
      });
      return true;
    }
    final selected = _selectedCell;
    if (isEraseKey(key) && selected != null) {
      setState(
        () => _marked.removeWhere(
          (m) => m.$1 == selected.$1 && m.$2 == selected.$2,
        ),
      );
      return true;
    }
    if (isConfirmKey(key)) {
      _onSubmit();
      return true;
    }
    if (key == LogicalKeyboardKey.escape &&
        (_activeNumber != null || selected != null)) {
      _clearSelection();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final current = challenge;
    final missed = _missed;
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);

    return TrainingGameScaffold(
      title: 'Candidate Killer',
      status: 'Score: $_score',
      best: _bestStreak != null ? 'Best: $_bestStreak' : null,
      timer: timer,
      runInProgress: !_gameOver,
      onKey: _onKey,
      onBackgroundTap: _clearSelection,
      prompt: current == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Find the eliminations from ${current.step.strategy.label}',
                ),
                if (missed != null)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'You missed ${missed.length} more '
                      'elimination${missed.length == 1 ? '' : 's'}.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
      board: loading || current == null
          ? TrainingLoading(onRetry: generationFailed ? retryGeneration : null)
          : _buildBoard(context, current),
      controls: missed != null
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _continue,
                  child: const Text('Continue'),
                ),
              ),
            )
          : TrainingKeypad(
              rows: [
                [
                  for (var d = 1; d <= 5; d++)
                    TrainingKey.digit(
                      d,
                      active: _activeNumber == d,
                      onTap: () => _onNumberTap(d),
                    ),
                ],
                [
                  for (var d = 6; d <= 9; d++)
                    TrainingKey.digit(
                      d,
                      active: _activeNumber == d,
                      onTap: () => _onNumberTap(d),
                    ),
                  TrainingKey.icon(
                    Icons.check_rounded,
                    label: 'Submit',
                    primary: true,
                    onTap: _marked.isNotEmpty ? _onSubmit : null,
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildBoard(BuildContext context, KillerChallenge c) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);
    final missed = _missed;

    TextStyle? markStyle(int row, int col, int digit) {
      final mark = (row, col, digit);
      final isMarked = _marked.contains(mark);
      if (missed != null) {
        // Reviewing a partial answer: found in green, missed in amber.
        if (isMarked) {
          return TextStyle(fontWeight: FontWeight.w700, color: colors.success);
        }
        if (missed.contains(mark)) {
          return TextStyle(fontWeight: FontWeight.w700, color: colors.warning);
        }
        return null;
      }
      if (isMarked) {
        return TextStyle(
          fontWeight: FontWeight.w700,
          color: colorScheme.error,
          decoration: TextDecoration.lineThrough,
          decorationColor: colorScheme.error,
        );
      }
      if (digit == _activeNumber) {
        return TextStyle(
          fontWeight: FontWeight.w700,
          color: colorScheme.primary,
        );
      }
      return null;
    }

    return TrainingBoard(
      onCellTap: _onCellTap,
      cellAt: (r, col) {
        final pos = (r, col);
        final value = c.boardValues[r][col];
        final candidates = c.candidates[r * 9 + col];
        final selected = _selectedCell == pos;
        final Color? background = selected
            ? colorScheme.primaryContainer
            : c.highlightCells.contains(pos)
            ? colorScheme.primary.withValues(alpha: 0.12)
            : c.regionHintCells.contains(pos)
            ? colorScheme.primary.withValues(alpha: 0.06)
            : null;

        if (value == 0 && candidates.isNotEmpty) {
          final struck = [
            for (final d in candidates)
              if (_marked.contains((r, col, d))) d,
          ];
          return TrainingCell(
            background: background,
            selected: selected,
            description: [
              describeCandidates(candidates),
              if (struck.isNotEmpty) 'marked to eliminate ${struck.join(', ')}',
            ].join(', '),
            child: CandidateMarks(
              digits: candidates,
              styleFor: (d) => markStyle(r, col, d),
            ),
          );
        }
        return TrainingCell(
          background: background,
          description: value == 0 ? 'empty' : '$value',
          child: value == 0
              ? null
              : BoardDigit(
                  value,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: c.isGiven[r][col]
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: colorScheme.onSurface,
                  ),
                ),
        );
      },
    );
  }
}
