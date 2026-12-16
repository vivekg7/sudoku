import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/round_timer.dart';
import '../../widgets/training/training_board.dart';
import '../../widgets/training/training_game_scaffold.dart';
import '../../widgets/training/training_keypad.dart';
import '../../widgets/training/training_keys.dart';
import 'candidate_fill_results_screen.dart';
import 'challenges/candidate_fill_challenge.dart';
import 'challenges/challenge_support.dart';
import 'training_rounds.dart';
import 'training_run.dart';

Future<CandidateFillChallenge?> _generateInBackground(
  CandidateFillRequest request,
) => generateInBackground(generateCandidateFillChallenge, request);

class CandidateFillScreen extends StatefulWidget {
  final CandidateFillMode mode;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  /// Builds challenges; defaults to a background isolate.
  final ChallengeGenerator<CandidateFillRequest, CandidateFillChallenge>
  generator;

  const CandidateFillScreen({
    super.key,
    required this.mode,
    required this.settings,
    required this.trainingStorage,
    this.generator = _generateInBackground,
  });

  @override
  State<CandidateFillScreen> createState() => _CandidateFillScreenState();
}

class _CandidateFillScreenState extends State<CandidateFillScreen>
    with
        SingleTickerProviderStateMixin,
        TrainingRounds<
          CandidateFillScreen,
          CandidateFillRequest,
          CandidateFillChallenge
        > {
  @override
  late final RoundTimer timer = RoundTimer(
    vsync: this,
    onExpired: () => _endGame(timedOut: true),
  );
  late final int? _bestStreak = widget.trainingStorage
      .getBest(TrainingStorageService.candidateFillKey(widget.mode))
      ?.streak;
  int _score = 0;
  bool _gameOver = false;

  /// The player's candidates per target cell.
  final Map<(int, int), Set<int>> _marks = {};

  /// Number-first input: the digit armed for tapping into cells.
  int? _activeNumber;

  /// Cell-first input: the cell digits go into.
  (int, int)? _selectedCell;

  @override
  bool get runOver => _gameOver;

  @override
  int get roundTimeMs => widget.mode.timeForRound(_score);

  @override
  ChallengeGenerator<CandidateFillRequest, CandidateFillChallenge>
  get generator => widget.generator;

  @override
  CandidateFillRequest requestAfter(CandidateFillChallenge? shown) => (
    mode: widget.mode,
    lastHouseType: shown?.houseType,
    lastHouseIndex: shown?.houseIndex,
    seed: null,
  );

  @override
  void resetRoundInput() {
    _marks
      ..clear()
      ..addAll({for (final cell in challenge!.emptyCells) cell: <int>{}});
    _activeNumber = null;
    _selectedCell = null;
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

  bool get _acceptsInput => !_gameOver && !loading && challenge != null;

  void _clearSelection() {
    if (_activeNumber == null && _selectedCell == null) return;
    setState(() {
      _activeNumber = null;
      _selectedCell = null;
    });
  }

  void _toggle((int, int) cell, int digit) {
    setState(() {
      final marks = _marks[cell]!;
      if (!marks.remove(digit)) marks.add(digit);
    });
  }

  void _onCellTap(int row, int col) {
    if (!_acceptsInput) return;
    final pos = (row, col);
    if (!challenge!.emptyCells.contains(pos)) {
      _clearSelection();
      return;
    }
    if (_activeNumber != null) {
      _toggle(pos, _activeNumber!);
    } else {
      setState(() => _selectedCell = _selectedCell == pos ? null : pos);
    }
  }

  void _onNumberTap(int value) {
    if (!_acceptsInput) return;
    if (_selectedCell != null) {
      _toggle(_selectedCell!, value);
    } else {
      setState(() => _activeNumber = _activeNumber == value ? null : value);
    }
  }

  void _onSubmit() {
    if (!_acceptsInput) return;
    final c = challenge!;
    final allCorrect = c.emptyCells.every((cell) {
      final marks = _marks[cell] ?? const <int>{};
      final correct = c.correctCandidates[cell]!;
      return marks.length == correct.length && marks.containsAll(correct);
    });
    if (allCorrect) {
      _score++;
      showNextChallenge();
    } else {
      _endGame(timedOut: false);
    }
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
      key: TrainingStorageService.candidateFillKey(widget.mode),
      score: score,
      ranked: _score > 0,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => CandidateFillResultsScreen(
          score: score,
          rank: rank,
          mode: widget.mode,
          timedOut: timedOut,
          challenge: challenge!,
          playerCandidates: {
            for (final e in _marks.entries) e.key: {...e.value},
          },
          settings: widget.settings,
          trainingStorage: widget.trainingStorage,
        ),
      ),
    );
  }

  bool _onKey(LogicalKeyboardKey key) {
    if (!_acceptsInput) return false;
    final digit = digitForKey(key);
    if (digit != null && digit > 0) {
      _onNumberTap(digit);
      return true;
    }
    final delta = arrowDelta(key);
    if (delta != null) {
      final empty = challenge!.emptyCells;
      setState(() {
        _activeNumber = null;
        _selectedCell = moveBoardCursor(
          _selectedCell,
          delta,
          selectable: (r, c) => empty.contains((r, c)),
        );
      });
      return true;
    }
    if (isEraseKey(key) && _selectedCell != null) {
      setState(() => _marks[_selectedCell!]!.clear());
      return true;
    }
    if (isConfirmKey(key)) {
      _onSubmit();
      return true;
    }
    if (key == LogicalKeyboardKey.escape &&
        (_activeNumber != null || _selectedCell != null)) {
      _clearSelection();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final current = challenge;
    return TrainingGameScaffold(
      title: 'Candidate Fill',
      status: 'Score: $_score',
      best: _bestStreak != null ? 'Best: $_bestStreak' : null,
      timer: timer,
      runInProgress: !_gameOver,
      onKey: _onKey,
      onBackgroundTap: _clearSelection,
      prompt: current != null
          ? Text(
              'Fill candidates for '
              '${houseLabel(current.houseType, current.houseIndex)}',
            )
          : null,
      board: loading || current == null
          ? TrainingLoading(onRetry: generationFailed ? retryGeneration : null)
          : _buildBoard(context, current),
      controls: TrainingKeypad(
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
              onTap: _onSubmit,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBoard(BuildContext context, CandidateFillChallenge c) {
    final colorScheme = Theme.of(context).colorScheme;
    return TrainingBoard(
      onCellTap: _onCellTap,
      cellAt: (r, col) {
        final pos = (r, col);
        final value = c.boardValues[r][col];
        final inRegion = c.regionCells.contains(pos);
        final selected = _selectedCell == pos;
        final Widget? child;
        final String description;
        if (c.emptyCells.contains(pos)) {
          final marks = _marks[pos] ?? const <int>{};
          description = 'to fill, ${describeCandidates(marks)}';
          child = CandidateMarks(
            digits: marks,
            styleFor: (d) => d == _activeNumber
                ? TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  )
                : null,
          );
        } else if (value == 0) {
          description = 'empty';
          child = null;
        } else {
          description = '$value';
          child = BoardDigit(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: c.isGiven[r][col] ? FontWeight.w600 : FontWeight.w400,
              // Dim everything outside the target house.
              color: colorScheme.onSurface.withValues(
                alpha: inRegion ? 1.0 : 0.4,
              ),
            ),
          );
        }
        return TrainingCell(
          background: selected
              ? colorScheme.primaryContainer
              : inRegion
              ? colorScheme.primary.withValues(alpha: 0.1)
              : null,
          selected: selected,
          description: description,
          child: child,
        );
      },
    );
  }
}
