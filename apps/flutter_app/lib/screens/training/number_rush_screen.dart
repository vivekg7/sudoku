import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/round_timer.dart';
import '../../widgets/training/training_game_scaffold.dart';
import '../../widgets/training/training_keypad.dart';
import '../../widgets/training/training_keys.dart';
import 'challenges/number_rush_challenge.dart';
import 'number_rush_results_screen.dart';
import 'training_run.dart';

class NumberRushScreen extends StatefulWidget {
  final NumberRushMode mode;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  /// Deals the challenges; seed it for repeatable tests.
  final Random? random;

  const NumberRushScreen({
    super.key,
    required this.mode,
    required this.settings,
    required this.trainingStorage,
    this.random,
  });

  @override
  State<NumberRushScreen> createState() => _NumberRushScreenState();
}

class _NumberRushScreenState extends State<NumberRushScreen>
    with SingleTickerProviderStateMixin {
  late final Random _random = widget.random ?? Random();
  late final RoundTimer _timer = RoundTimer(
    vsync: this,
    onExpired: () => _endGame(null),
  );
  late RushChallenge _challenge;
  late final int? _bestStreak = widget.trainingStorage
      .getBest(TrainingStorageService.numberRushKey(widget.mode))
      ?.streak;
  int _score = 0;
  bool _gameOver = false;

  @override
  void initState() {
    super.initState();
    _challenge = _deal(lastAnswer: 0);
    _timer.startRound(widget.mode.timeForRound(0));
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  RushChallenge _deal({required int lastAnswer}) => nextRushChallenge(
    _random,
    houseTypes: widget.mode.houseTypes,
    lastAnswer: lastAnswer,
  );

  void _onNumberTap(int value) {
    if (_gameOver) return;
    if (value != _challenge.answer) {
      _endGame(value);
      return;
    }
    setState(() {
      _score++;
      _challenge = _deal(lastAnswer: _challenge.answer);
    });
    _timer.startRound(widget.mode.timeForRound(_score));
  }

  Future<void> _endGame(int? wrongAnswer) async {
    if (_gameOver) return;
    _timer.finish();
    setState(() => _gameOver = true);

    final score = TrainingScore(
      streak: _score,
      totalTimeMs: _timer.elapsedMs,
      playedAt: DateTime.now(),
    );
    final rank = await recordTrainingRun(
      widget.trainingStorage,
      key: TrainingStorageService.numberRushKey(widget.mode),
      score: score,
      ranked: _score > 0,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NumberRushResultsScreen(
          score: score,
          rank: rank,
          mode: widget.mode,
          wrongAnswer: wrongAnswer,
          challenge: _challenge,
          settings: widget.settings,
          trainingStorage: widget.trainingStorage,
        ),
      ),
    );
  }

  bool _onKey(LogicalKeyboardKey key) {
    final digit = digitForKey(key);
    if (digit == null || digit == 0) return false;
    _onNumberTap(digit);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final circular = widget.settings.boardLayout == BoardLayout.circular;
    return TrainingGameScaffold(
      title: 'Number Rush',
      status: 'Score: $_score',
      best: _bestStreak != null ? 'Best: $_bestStreak' : null,
      timer: _timer,
      runInProgress: !_gameOver,
      onKey: _onKey,
      board: NumberRushHouse(challenge: _challenge, circular: circular),
      controls: TrainingKeypad(
        circular: circular,
        fillRows: false,
        rows: [
          for (final digits in const [
            [1, 2, 3, 4, 5],
            [6, 7, 8, 9],
          ])
            [
              for (final d in digits)
                TrainingKey.digit(
                  d,
                  onTap: _gameOver ? null : () => _onNumberTap(d),
                ),
            ],
        ],
      ),
    );
  }
}

/// A Number Rush house: a 3x3 box, or a row or column of nine.
///
/// The missing cell shows "?" — or, with [revealAnswer], the answer.
class NumberRushHouse extends StatelessWidget {
  final RushChallenge challenge;
  final bool circular;
  final bool revealAnswer;

  const NumberRushHouse({
    super.key,
    required this.challenge,
    required this.circular,
    this.revealAnswer = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final house = switch (challenge.houseType) {
      HouseType.box => 'Box',
      HouseType.row => 'Row',
      HouseType.column => 'Column',
    };
    final shown = [
      for (final v in challenge.cells)
        if (v != null) '$v' else (revealAnswer ? '${challenge.answer}' : '?'),
    ];
    final label = revealAnswer
        ? '$house: ${shown.join(', ')}. The missing digit was '
              '${challenge.answer}.'
        : '$house: ${shown.join(', ')}. Which digit is missing?';

    final Widget grid;
    if (challenge.houseType == HouseType.box) {
      grid = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220, maxHeight: 220),
        child: AspectRatio(
          aspectRatio: 1,
          child: Column(
            children: [
              for (var r = 0; r < 3; r++)
                Expanded(
                  child: Row(
                    children: [
                      for (var c = 0; c < 3; c++)
                        Expanded(child: _cell(context, r * 3 + c)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    } else {
      grid = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AspectRatio(
            aspectRatio: 9,
            child: Row(
              children: [
                for (var i = 0; i < 9; i++) Expanded(child: _cell(context, i)),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: challenge.houseType == HouseType.box
          ? grid
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  house,
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                grid,
              ],
            ),
    );
  }

  Widget _cell(BuildContext context, int index) {
    final colorScheme = Theme.of(context).colorScheme;
    final value = challenge.cells[index];
    final missing = value == null;
    final shape = circular
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));

    final String text;
    final TextStyle style;
    if (!missing) {
      text = '$value';
      style = TextStyle(fontSize: 28, color: colorScheme.onSurface);
    } else if (revealAnswer) {
      text = '${challenge.answer}';
      style = TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: colorScheme.primary,
      );
    } else {
      text = '?';
      style = TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w300,
        color: colorScheme.primary.withValues(alpha: 0.5),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: missing
            ? colorScheme.primaryContainer.withValues(
                alpha: revealAnswer ? 1 : 0.3,
              )
            : colorScheme.surfaceContainerLow,
        shape: shape,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Text(text, style: style),
            ),
          ),
        ),
      ),
    );
  }
}
