import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/widgets/training/round_timer.dart';
import 'package:sudoku/widgets/training/training_game_scaffold.dart';

import 'helpers.dart';

/// A minimal game: one timed round of 10 s.
class _TimedGame extends StatefulWidget {
  final void Function()? onExpired;

  const _TimedGame({this.onExpired});

  @override
  State<_TimedGame> createState() => _TimedGameState();
}

class _TimedGameState extends State<_TimedGame>
    with SingleTickerProviderStateMixin {
  late final RoundTimer timer = RoundTimer(
    vsync: this,
    onExpired: () => widget.onExpired?.call(),
  );
  final keys = <LogicalKeyboardKey>[];

  @override
  void initState() {
    super.initState();
    timer.startRound(10000);
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TrainingGameScaffold(
      title: 'Test Game',
      status: 'Score: 0',
      best: 'Best: 3',
      timer: timer,
      runInProgress: true,
      onKey: (key) {
        keys.add(key);
        return true;
      },
      board: const Text('board'),
    );
  }
}

void main() {
  _TimedGameState state(WidgetTester tester) =>
      tester.state<_TimedGameState>(find.byType(_TimedGame));

  Future<void> launch(WidgetTester tester, {void Function()? onExpired}) async {
    await pumpTrainingApp(
      tester,
      LaunchPad(screen: _TimedGame(onExpired: onExpired)),
    );
    await tester.tap(find.text('launch'));
    // Not pumpAndSettle: it would run the countdown to the end.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('shows status, best and a timer bar that drains', (tester) async {
    await launch(tester);
    expect(find.text('Score: 0'), findsOneWidget);
    expect(find.text('Best: 3'), findsOneWidget);
    expect(find.byType(TrainingTimerBar), findsOneWidget);

    final start = state(tester).timer.progress.value;
    await tester.pump(const Duration(seconds: 5));
    expect(state(tester).timer.progress.value - start, closeTo(0.5, 0.01));
  });

  testWidgets('round expires after its duration', (tester) async {
    var expired = 0;
    await launch(tester, onExpired: () => expired++);
    await tester.pump(const Duration(seconds: 9));
    expect(expired, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(expired, 1);
  });

  testWidgets('close asks to confirm and pauses the clock meanwhile', (
    tester,
  ) async {
    await launch(tester);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byTooltip('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Leave this run?'), findsOneWidget);

    final timer = state(tester).timer;
    final pausedAt = timer.progress.value;
    final elapsed = timer.elapsedMs;
    await tester.pump(const Duration(seconds: 30));
    expect(timer.progress.value, pausedAt);
    expect(timer.isPaused, isTrue);
    expect(timer.elapsedMs, elapsed);

    await tester.tap(find.text('Keep playing'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Leave this run?'), findsNothing);
    expect(find.text('board'), findsOneWidget);
    expect(timer.isPaused, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(timer.progress.value, greaterThan(pausedAt));
  });

  testWidgets('leaving the app pauses the round until it returns', (
    tester,
  ) async {
    await launch(tester);
    final timer = state(tester).timer;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final elapsed = timer.elapsedMs;
    await tester.pump(const Duration(seconds: 30));
    expect(timer.isPaused, isTrue);
    expect(timer.elapsedMs, elapsed);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(timer.isPaused, isFalse);
    expect(timer.elapsedMs, greaterThan(elapsed));
  });

  testWidgets('system back asks too, and Leave pops the game', (tester) async {
    await launch(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Leave this run?'), findsOneWidget);

    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.byType(_TimedGame), findsNothing);
    expect(find.text('launch'), findsOneWidget);
  });

  testWidgets('Escape asks to leave when the game does not use it', (
    tester,
  ) async {
    await pumpTrainingApp(
      tester,
      LaunchPad(
        screen: Builder(
          builder: (context) => TrainingGameScaffold(
            title: 'Test',
            status: 'Score: 0',
            runInProgress: true,
            onKey: (_) => false,
            board: const SizedBox(),
          ),
        ),
      ),
    );
    await tester.tap(find.text('launch'));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Leave this run?'), findsOneWidget);
  });

  testWidgets('routes key presses to the game', (tester) async {
    await launch(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(state(tester).keys, [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.enter,
    ]);
  });

  testWidgets('a round started while paused waits for resume', (tester) async {
    await launch(tester);
    final timer = state(tester).timer
      ..pause()
      ..startRound(5000);
    await tester.pump(const Duration(seconds: 3));
    expect(timer.progress.value, 0);
    timer.resume();
    await tester.pump(); // The countdown's first tick.
    await tester.pump(const Duration(seconds: 1));
    expect(timer.progress.value, closeTo(0.2, 0.05));
  });

  testWidgets('hold stops the clock between rounds', (tester) async {
    await launch(tester);
    await tester.pump(const Duration(seconds: 1));
    final timer = state(tester).timer..hold();
    final elapsed = timer.elapsedMs;
    await tester.pump(const Duration(seconds: 20));
    expect(timer.elapsedMs, elapsed);
    expect(timer.isTicking, isFalse);
  });
}
