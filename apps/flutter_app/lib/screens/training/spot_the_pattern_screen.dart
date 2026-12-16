import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../../services/settings_service.dart';
import '../../services/training_storage_service.dart';
import '../../widgets/guide/walkthrough_board_widget.dart';
import '../../widgets/training/round_timer.dart';
import '../../widgets/training/training_game_scaffold.dart';
import '../../widgets/training/training_keys.dart';
import 'challenges/challenge_support.dart';
import 'challenges/spot_the_pattern_challenge.dart';
import 'spot_the_pattern_results_screen.dart';
import 'training_rounds.dart';
import 'training_run.dart';

Future<PatternChallenge?> _generateInBackground(PatternRequest request) =>
    generateInBackground(generatePatternChallenge, request);

class SpotThePatternScreen extends StatefulWidget {
  final SpotThePatternMode mode;
  final SettingsService settings;
  final TrainingStorageService trainingStorage;

  /// Builds challenges; defaults to a background isolate.
  final ChallengeGenerator<PatternRequest, PatternChallenge> generator;

  const SpotThePatternScreen({
    super.key,
    required this.mode,
    required this.settings,
    required this.trainingStorage,
    this.generator = _generateInBackground,
  });

  @override
  State<SpotThePatternScreen> createState() => _SpotThePatternScreenState();
}

class _SpotThePatternScreenState extends State<SpotThePatternScreen>
    with
        SingleTickerProviderStateMixin,
        TrainingRounds<SpotThePatternScreen, PatternRequest, PatternChallenge> {
  @override
  late final RoundTimer timer = RoundTimer(
    vsync: this,
    onExpired: () => _endGame(null),
  );
  late final int? _bestStreak = widget.trainingStorage
      .getBest(TrainingStorageService.spotThePatternKey(widget.mode))
      ?.streak;
  int _score = 0;
  bool _gameOver = false;

  // Variety: the last three strategies asked, and how often each came up.
  List<StrategyType> _recent = const [];
  Map<StrategyType, int> _counts = const {};

  /// Each round's strategy and whether the player got it, for the results.
  final List<(StrategyType, bool)> _roundHistory = [];

  @override
  bool get runOver => _gameOver;

  @override
  int get roundTimeMs => widget.mode.timeForRound(_score);

  @override
  ChallengeGenerator<PatternRequest, PatternChallenge> get generator =>
      widget.generator;

  @override
  PatternRequest requestAfter(PatternChallenge? shown) {
    if (shown == null) {
      return (
        mode: widget.mode,
        round: 0,
        recent: _recent,
        counts: _counts,
        seed: null,
      );
    }
    final next = recordStrategy(_recent, _counts, shown.correctStrategy);
    return (
      mode: widget.mode,
      round: _score + 1,
      recent: next.recent,
      counts: next.counts,
      seed: null,
    );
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

  void _onOptionTap(StrategyType tapped) {
    final current = challenge;
    if (_gameOver || loading || current == null) return;

    final correct = tapped == current.correctStrategy;
    _roundHistory.add((current.correctStrategy, correct));
    if (!correct) {
      _endGame(tapped);
      return;
    }
    _score++;
    final next = recordStrategy(_recent, _counts, tapped);
    _recent = next.recent;
    _counts = next.counts;
    showNextChallenge();
  }

  Future<void> _endGame(StrategyType? wrongAnswer) async {
    if (_gameOver) return;
    timer.finish();
    setState(() => _gameOver = true);

    final score = TrainingScore(
      streak: _score,
      totalTimeMs: timer.elapsedMs,
      playedAt: DateTime.now(),
    );
    // Unlike the other games, Spot the Pattern has always ranked runs that
    // ended at zero; kept so existing leaderboards stay comparable.
    final rank = await recordTrainingRun(
      widget.trainingStorage,
      key: TrainingStorageService.spotThePatternKey(widget.mode),
      score: score,
      ranked: true,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SpotThePatternResultsScreen(
          score: score,
          rank: rank,
          mode: widget.mode,
          wrongAnswer: wrongAnswer,
          challenge: challenge!,
          roundHistory: _roundHistory,
          settings: widget.settings,
          trainingStorage: widget.trainingStorage,
        ),
      ),
    );
  }

  bool _onKey(LogicalKeyboardKey key) {
    final current = challenge;
    final digit = digitForKey(key);
    if (current == null || digit == null) return false;
    if (digit < 1 || digit > current.options.length) return false;
    _onOptionTap(current.options[digit - 1]);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final current = challenge;
    final ready = !loading && current != null;
    return TrainingGameScaffold(
      title: 'Spot the Pattern',
      status: 'Score: $_score',
      best: _bestStreak != null ? 'Best: $_bestStreak' : null,
      timer: timer,
      runInProgress: !_gameOver,
      onKey: _onKey,
      prompt: const Text('Which strategy applies here?'),
      board: ready
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: WalkthroughBoardWidget(
                board: current.boardValues,
                candidates: current.candidates,
              ),
            )
          : TrainingLoading(onRetry: generationFailed ? retryGeneration : null),
      controls: ready ? _options(current.options) : null,
    );
  }

  /// The four answers in a 2x2 grid.
  Widget _options(List<StrategyType> options) {
    Widget option(int i) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: FilledButton.tonal(
          onPressed: () => _onOptionTap(options[i]),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          ),
          child: Text(
            options[i].label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var row = 0; row < options.length; row += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  option(row),
                  if (row + 1 < options.length) option(row + 1),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
