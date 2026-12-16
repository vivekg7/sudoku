import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/round_timer.dart';
import '../../widgets/training/training_board.dart';
import '../../widgets/training/training_game_scaffold.dart';
import '../../widgets/training/training_keys.dart';
import 'challenges/challenge_support.dart';
import 'challenges/where_does_n_go_challenge.dart';
import 'training_rounds.dart';
import 'training_run.dart';
import 'where_does_n_go_results_screen.dart';

Future<WhereDoesNGoChallenge?> _generateInBackground(
  WhereDoesNGoRequest request,
) => generateInBackground(generateWhereDoesNGoChallenge, request);

class WhereDoesNGoScreen extends StatefulWidget {
  final WhereDoesNGoMode mode;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  /// Builds challenges; defaults to a background isolate.
  final ChallengeGenerator<WhereDoesNGoRequest, WhereDoesNGoChallenge>
  generator;

  const WhereDoesNGoScreen({
    super.key,
    required this.mode,
    required this.settings,
    required this.trainingStorage,
    this.generator = _generateInBackground,
  });

  @override
  State<WhereDoesNGoScreen> createState() => _WhereDoesNGoScreenState();
}

class _WhereDoesNGoScreenState extends State<WhereDoesNGoScreen>
    with
        SingleTickerProviderStateMixin,
        TrainingRounds<
          WhereDoesNGoScreen,
          WhereDoesNGoRequest,
          WhereDoesNGoChallenge
        > {
  @override
  late final RoundTimer timer = RoundTimer(
    vsync: this,
    onExpired: () => _endGame(null),
  );
  late final int? _bestStreak = widget.trainingStorage
      .getBest(TrainingStorageService.whereDoesNGoKey(widget.mode))
      ?.streak;
  int _score = 0;
  bool _gameOver = false;
  (int, int)? _cursor;

  @override
  bool get runOver => _gameOver;

  @override
  int get roundTimeMs => widget.mode.timeForRound(_score);

  @override
  ChallengeGenerator<WhereDoesNGoRequest, WhereDoesNGoChallenge>
  get generator => widget.generator;

  @override
  WhereDoesNGoRequest requestAfter(WhereDoesNGoChallenge? shown) =>
      (mode: widget.mode, lastDigit: shown?.targetDigit ?? 0, seed: null);

  @override
  void resetRoundInput() => _cursor = null;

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

  void _onCellTap(int row, int col) {
    final current = challenge;
    if (_gameOver || loading || current == null) return;
    if (current.boardValues[row][col] != 0) return;

    if (row == current.targetRow && col == current.targetCol) {
      _score++;
      showNextChallenge();
    } else {
      _endGame((row: row, col: col));
    }
  }

  Future<void> _endGame(({int row, int col})? wrongCell) async {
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
      key: TrainingStorageService.whereDoesNGoKey(widget.mode),
      score: score,
      ranked: _score > 0,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => WhereDoesNGoResultsScreen(
          score: score,
          rank: rank,
          mode: widget.mode,
          wrongCell: wrongCell,
          challenge: challenge!,
          settings: widget.settings,
          trainingStorage: widget.trainingStorage,
        ),
      ),
    );
  }

  bool _onKey(LogicalKeyboardKey key) {
    final delta = arrowDelta(key);
    if (delta != null) {
      setState(() => _cursor = moveBoardCursor(_cursor ?? (4, 4), delta));
      return true;
    }
    final cursor = _cursor;
    if (cursor != null &&
        (isConfirmKey(key) || key == LogicalKeyboardKey.space)) {
      _onCellTap(cursor.$1, cursor.$2);
      return true;
    }
    if (key == LogicalKeyboardKey.escape && cursor != null) {
      setState(() => _cursor = null);
      return true;
    }
    return false;
  }

  String _prompt(WhereDoesNGoChallenge c) {
    if (widget.mode == WhereDoesNGoMode.sprint) {
      return 'Where does ${c.targetDigit} go?';
    }
    return 'Where does ${c.targetDigit} go in '
        '${houseLabel(c.houseType, c.houseIndex)}?';
  }

  @override
  Widget build(BuildContext context) {
    final current = challenge;
    return TrainingGameScaffold(
      title: 'Where Does N Go?',
      status: 'Score: $_score',
      best: _bestStreak != null ? 'Best: $_bestStreak' : null,
      timer: timer,
      runInProgress: !_gameOver,
      onKey: _onKey,
      prompt: current != null ? Text(_prompt(current)) : null,
      board: loading || current == null
          ? TrainingLoading(onRetry: generationFailed ? retryGeneration : null)
          : _buildBoard(context, current),
    );
  }

  Widget _buildBoard(BuildContext context, WhereDoesNGoChallenge c) {
    final colorScheme = Theme.of(context).colorScheme;
    final highlighted = widget.mode.highlightHouse
        ? houseCells(c.houseType, c.houseIndex)
        : const <(int, int)>{};

    return TrainingBoard(
      cursor: _cursor,
      onCellTap: _onCellTap,
      isTappable: (r, col) => c.boardValues[r][col] == 0,
      cellAt: (r, col) {
        final value = c.boardValues[r][col];
        final given = c.isGiven[r][col];
        return TrainingCell(
          background: highlighted.contains((r, col))
              ? colorScheme.primary.withValues(alpha: 0.1)
              : null,
          description: value == 0 ? 'empty' : '$value',
          child: value == 0
              ? null
              : BoardDigit(
                  value,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: given ? FontWeight.w600 : FontWeight.w400,
                    color: given
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
        );
      },
    );
  }
}
