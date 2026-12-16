import 'package:material_ui/material_ui.dart';

/// The clock behind a timed training run.
///
/// It combines the per-round countdown (drawn as the timer bar) with a
/// stopwatch for the run's total time, which ranks equal streaks on the
/// leaderboard. Every game used to wire an [AnimationController] and a
/// [Stopwatch] together by hand; this keeps the rules in one place:
///
/// * [startRound] restarts the countdown and keeps the total running.
/// * [hold] stops both while the next challenge is being generated, so the
///   player is never charged for time they could not play.
/// * [pause] / [resume] freeze everything while a dialog covers the board. A
///   round started while paused (generation finishing under the dialog) waits
///   for [resume].
/// * [finish] stops for good when the run ends.
///
/// A round started with a null duration has no countdown — Bulls & Cows'
/// Chill mode — and only the total time runs.
class RoundTimer {
  final AnimationController _countdown;
  final Stopwatch _total = Stopwatch();
  final VoidCallback onExpired;

  bool _roundActive = false;
  bool _hasCountdown = false;
  bool _paused = false;
  bool _finished = false;

  RoundTimer({required TickerProvider vsync, required this.onExpired})
    // `preserve`: the countdown is game time, not decoration. With the
    // default behaviour, the platform's "remove animations" setting would
    // cut every round to a twentieth of its length.
    : _countdown = AnimationController(
        vsync: vsync,
        animationBehavior: AnimationBehavior.preserve,
      ) {
    _countdown.addStatusListener((status) {
      if (status == AnimationStatus.completed && _roundActive && !_finished) {
        _roundActive = false;
        onExpired();
      }
    });
  }

  /// Fraction of the current round already used: 0 at the start, 1 when
  /// time is up.
  Animation<double> get progress => _countdown;

  /// Total time spent playing this run.
  int get elapsedMs => _total.elapsedMilliseconds;

  bool get isPaused => _paused;

  /// Whether the countdown is currently ticking.
  bool get isTicking => _countdown.isAnimating;

  /// Starts a new round lasting [durationMs] (null for an untimed round).
  void startRound(int? durationMs) {
    if (_finished) return;
    _roundActive = true;
    _hasCountdown = durationMs != null;
    _countdown.stop();
    if (durationMs != null) {
      _countdown.duration = Duration(milliseconds: durationMs);
    }
    _countdown.value = 0;
    if (!_paused) _run();
  }

  /// Stops the clock between rounds, e.g. while generating the next one.
  void hold() {
    _roundActive = false;
    _countdown.stop();
    _total.stop();
  }

  /// Freezes the clock, keeping the round's remaining time.
  void pause() {
    if (_paused || _finished) return;
    _paused = true;
    _countdown.stop();
    _total.stop();
  }

  /// Undoes [pause].
  void resume() {
    if (!_paused || _finished) return;
    _paused = false;
    if (_roundActive) _run();
  }

  /// Stops the clock for good.
  void finish() {
    _finished = true;
    _roundActive = false;
    _countdown.stop();
    _total.stop();
  }

  void dispose() => _countdown.dispose();

  void _run() {
    _total.start();
    if (_hasCountdown) _countdown.forward();
  }
}
