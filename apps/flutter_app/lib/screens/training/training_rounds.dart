import 'package:material_ui/material_ui.dart';

import '../../widgets/training/round_timer.dart';
import 'challenges/challenge_support.dart';

/// Round flow for the training games whose challenges come from the
/// puzzle generator (Where Does N Go?, Candidate Fill, Spot the Pattern,
/// Candidate Killer).
///
/// Challenges are generated in the background: while round N is played,
/// round N+1 is already being built from the state the run will be in if
/// the player gets round N right. The clock is held whenever the player has
/// to wait for one.
mixin TrainingRounds<W extends StatefulWidget, R, C> on State<W> {
  /// The run's clock.
  RoundTimer get timer;

  /// Whether the run has ended.
  bool get runOver;

  /// Time allowed for the round about to start.
  int get roundTimeMs;

  /// Builds challenges; usually [generateInBackground] around a generator.
  ChallengeGenerator<R, C> get generator;

  /// The request for the challenge after [shown] (null: the first round),
  /// assuming [shown] is answered correctly.
  R requestAfter(C? shown);

  /// Clears per-round input; runs inside `setState` as a challenge appears.
  void resetRoundInput() {}

  /// The challenge on screen; null until the first one is ready.
  C? challenge;

  /// Waiting for a challenge.
  bool loading = true;

  /// Generation gave up; the board offers to try again.
  bool generationFailed = false;

  final _prefetcher = ChallengePrefetcher<C>();
  bool _waiting = false;

  /// Generates and shows the first challenge. Call from `initState`.
  void startRounds() {
    _prefetch(null);
    showNextChallenge();
  }

  /// Shows the prefetched challenge (waiting for it if need be), starts its
  /// round and begins on the one after.
  Future<void> showNextChallenge() async {
    if (_waiting) return;
    _waiting = true;
    timer.hold();
    // Skipped on the first call, which comes from initState.
    if (!loading || generationFailed) {
      setState(() {
        loading = true;
        generationFailed = false;
      });
    }
    final next = await _prefetcher.take();
    _waiting = false;
    if (!mounted || runOver) return;
    if (next == null) {
      setState(() => generationFailed = true);
      return;
    }
    setState(() {
      challenge = next;
      loading = false;
      resetRoundInput();
    });
    timer.startRound(roundTimeMs);
    _prefetch(next);
  }

  /// After generation gave up: tries again.
  void retryGeneration() {
    _prefetcher.retry();
    showNextChallenge();
  }

  void _prefetch(C? shown) {
    // Build the request now, so a retry asks for the same thing even after
    // the score has moved on.
    final request = requestAfter(shown);
    _prefetcher.prefetch(() => generator(request));
  }
}
