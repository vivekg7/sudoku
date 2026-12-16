import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/training/round_timer.dart';
import '../../widgets/training/training_colors.dart';
import '../../widgets/training/training_game_scaffold.dart';
import '../../widgets/training/training_keypad.dart';
import '../../widgets/training/training_keys.dart';
import 'bulls_and_cows_results_screen.dart';
import 'challenges/bulls_and_cows_logic.dart';
import 'training_run.dart';

class BullsAndCowsScreen extends StatefulWidget {
  final BullsAndCowsMode mode;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  /// Picks the secret; seed it for repeatable tests.
  final Random? random;

  const BullsAndCowsScreen({
    super.key,
    required this.mode,
    required this.settings,
    required this.trainingStorage,
    this.random,
  });

  @override
  State<BullsAndCowsScreen> createState() => _BullsAndCowsScreenState();
}

class _BullsAndCowsScreenState extends State<BullsAndCowsScreen>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  late final RoundTimer _timer = RoundTimer(vsync: this, onExpired: _onTimeout);
  late final List<int> _secret = generateSecret(
    widget.random ?? Random(),
    allowRepeats: widget.mode.allowRepeats,
  );
  late final int? _bestGuesses = widget.trainingStorage
      .getBest(TrainingStorageService.bullsAndCowsKey(widget.mode))
      ?.streak;

  final List<BullsAndCowsGuess> _guesses = [];
  final List<int> _input = [];
  bool _solved = false;
  bool _gameOver = false;

  bool get _finished => _solved || _gameOver;

  @override
  void initState() {
    super.initState();
    _startGuessClock();
  }

  @override
  void dispose() {
    _timer.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Restarts the per-guess countdown (timed modes) and keeps the total
  /// running.
  void _startGuessClock() =>
      _timer.startRound(widget.mode.hasTimer ? widget.mode.timerMs : null);

  bool _canType(int digit) =>
      !_finished &&
      _input.length < 4 &&
      (widget.mode.allowRepeats || !_input.contains(digit));

  void _onDigitTap(int digit) {
    if (!_canType(digit)) return;
    setState(() => _input.add(digit));
  }

  void _onBackspace() {
    if (_finished || _input.isEmpty) return;
    setState(() => _input.removeLast());
  }

  void _onSubmit() {
    if (_finished || _input.length != 4) return;
    final guess = List<int>.of(_input);
    final result = scoreGuess(_secret, guess);
    setState(() {
      _guesses.add(
        BullsAndCowsGuess(
          digits: guess,
          bulls: result.bulls,
          cows: result.cows,
        ),
      );
      _input.clear();
    });
    _scrollToLatest();

    if (result.bulls == 4) {
      _finish(solved: true);
    } else if (_guesses.length >= widget.mode.maxGuesses) {
      _finish(solved: false);
    } else {
      _startGuessClock();
    }
  }

  /// The guess timer ran out: the turn is forfeited, with no feedback.
  void _onTimeout() {
    if (_finished) return;
    setState(() {
      _guesses.add(const BullsAndCowsGuess.timedOut());
      _input.clear();
    });
    _scrollToLatest();
    if (_guesses.length >= widget.mode.maxGuesses) {
      _finish(solved: false);
    } else {
      _startGuessClock();
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Ends the game: saves the result, lets the final row sit on screen for a
  /// moment, then shows the results.
  ///
  /// The result is saved before the pause rather than after it. Saving
  /// after meant that leaving during the pause — the run is already over,
  /// so leaving no longer asks — threw away a solve.
  Future<void> _finish({required bool solved}) async {
    if (_finished) return;
    _timer.finish();
    setState(() {
      _solved = solved;
      _gameOver = !solved;
    });

    final score = TrainingScore(
      // The leaderboard's "streak" field holds the guess count here.
      streak: _guesses.where((g) => !g.timedOut).length,
      totalTimeMs: _timer.elapsedMs,
      playedAt: DateTime.now(),
    );
    final (rank, _) = await (
      recordTrainingRun(
        widget.trainingStorage,
        key: TrainingStorageService.bullsAndCowsKey(widget.mode),
        score: score,
        ranked: solved,
        compareFn: TrainingScore.compareLowerBetter,
      ),
      Future<void>.delayed(Duration(milliseconds: solved ? 600 : 400)),
    ).wait;

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => BullsAndCowsResultsScreen(
          score: score,
          rank: rank,
          mode: widget.mode,
          solved: solved,
          secret: _secret,
          guesses: _guesses,
          settings: widget.settings,
          trainingStorage: widget.trainingStorage,
        ),
      ),
    );
  }

  bool _onKey(LogicalKeyboardKey key) {
    final digit = digitForKey(key);
    if (digit != null) {
      _onDigitTap(digit);
      return true;
    }
    if (isEraseKey(key)) {
      _onBackspace();
      return true;
    }
    if (isConfirmKey(key)) {
      _onSubmit();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final turn = min(_guesses.length + 1, widget.mode.maxGuesses);
    return TrainingGameScaffold(
      title: 'Bulls & Cows',
      status: 'Guess $turn of ${widget.mode.maxGuesses}',
      best: _bestGuesses != null ? 'Best: $_bestGuesses' : null,
      timer: _timer,
      showTimerBar: widget.mode.hasTimer,
      runInProgress: !_finished,
      onKey: _onKey,
      prompt: Text(
        'Guess the 4-digit number',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      board: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
        children: [
          for (var i = 0; i < _guesses.length; i++)
            BullsAndCowsGuessRow(index: i, guess: _guesses[i]),
          if (!_finished) _currentInputRow(context),
        ],
      ),
      controls: TrainingKeypad(
        rows: [
          [
            for (var d = 1; d <= 5; d++)
              TrainingKey.digit(
                d,
                onTap: _canType(d) ? () => _onDigitTap(d) : null,
              ),
          ],
          [
            for (final d in const [6, 7, 8, 9, 0])
              TrainingKey.digit(
                d,
                onTap: _canType(d) ? () => _onDigitTap(d) : null,
              ),
          ],
          [
            TrainingKey.icon(
              Icons.backspace_outlined,
              label: 'Delete',
              onTap: !_finished && _input.isNotEmpty ? _onBackspace : null,
            ),
            TrainingKey.icon(
              Icons.check_rounded,
              label: 'Submit guess',
              primary: true,
              onTap: !_finished && _input.length == 4 ? _onSubmit : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _currentInputRow(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      label:
          'Guess ${_guesses.length + 1}, '
          '${_input.isEmpty ? 'empty' : 'typed ${_input.join(' ')}'}',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            _GuessNumber(index: _guesses.length, current: true),
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              if (i < _input.length)
                _DigitTile(digit: _input[i], highlight: true)
              else
                const _EmptySlot(),
            ],
          ],
        ),
      ),
    );
  }
}

/// One row of guess history: the guess and its bulls and cows.
class BullsAndCowsGuessRow extends StatelessWidget {
  final int index;
  final BullsAndCowsGuess guess;

  /// The smaller style used on the results screen.
  final bool dense;

  const BullsAndCowsGuessRow({
    super.key,
    required this.index,
    required this.guess,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = TrainingColors.of(context);
    final solved = guess.bulls == 4 && !guess.timedOut;
    final countSize = dense ? 14.0 : 16.0;
    final letterSize = dense ? 11.0 : 12.0;

    final label = guess.timedOut
        ? 'Guess ${index + 1}, timed out'
        : 'Guess ${index + 1}, ${guess.digits.join(' ')}: '
              '${guess.bulls} bulls, ${guess.cows} cows';

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        margin: EdgeInsets.only(bottom: dense ? 4 : 6),
        padding: dense
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: solved
              ? colorScheme.primary.withValues(alpha: dense ? 0.08 : 0.1)
              : colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(dense ? 8 : 10),
        ),
        child: Row(
          children: [
            _GuessNumber(index: index, dense: dense),
            if (guess.timedOut)
              Expanded(
                child: Text(
                  '— timed out —',
                  style: TextStyle(
                    fontSize: dense ? 13 : 14,
                    fontStyle: FontStyle.italic,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
              )
            else ...[
              // Shrinks rather than overflows with very large text.
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        for (var i = 0; i < guess.digits.length; i++) ...[
                          if (i > 0) SizedBox(width: dense ? 6 : 8),
                          dense
                              ? Text(
                                  '${guess.digits[i]}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurface,
                                  ),
                                )
                              : _DigitTile(
                                  digit: guess.digits[i],
                                  highlight: solved,
                                ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${guess.bulls}',
                style: TextStyle(
                  fontSize: countSize,
                  fontWeight: FontWeight.w700,
                  color: colors.success,
                ),
              ),
              Text(
                'B',
                style: TextStyle(fontSize: letterSize, color: colors.success),
              ),
              SizedBox(width: dense ? 4 : 10),
              Text(
                '${guess.cows}',
                style: TextStyle(
                  fontSize: countSize,
                  fontWeight: FontWeight.w700,
                  color: colors.warning,
                ),
              ),
              Text(
                'C',
                style: TextStyle(fontSize: letterSize, color: colors.warning),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GuessNumber extends StatelessWidget {
  final int index;
  final bool current;
  final bool dense;

  const _GuessNumber({
    required this.index,
    this.current = false,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: dense ? 28 : 32),
      child: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Text(
          '#${index + 1}',
          style: TextStyle(
            fontSize: dense ? 12 : 13,
            fontWeight: dense ? FontWeight.w400 : FontWeight.w500,
            color: current ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _DigitTile extends StatelessWidget {
  final int digit;
  final bool highlight;

  const _DigitTile({required this.digit, required this.highlight});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: highlight
            ? colorScheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$digit',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.onSurfaceVariant
                .withValues(alpha: 0.3),
            width: 2,
          ),
        ),
      ),
    );
  }
}
