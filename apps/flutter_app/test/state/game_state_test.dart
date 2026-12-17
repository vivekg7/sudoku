import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/state/game_state.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../helpers/fixtures.dart';

void main() {
  late FakeStopwatch stopwatch;
  late GameState state;
  late bool disposed;

  setUp(() {
    stopwatch = FakeStopwatch();
    state = GameState(stopwatch: stopwatch);
    disposed = false;
  });

  tearDown(() {
    if (!disposed) state.dispose();
  });

  void place(int r, int c, int value) {
    state.selectCell(r, c);
    state.enterValue(value);
  }

  void advance(int seconds) => stopwatch.advance(Duration(seconds: seconds));

  group('undo / redo', () {
    test('restores the value and the auto-removed peer candidates', () {
      state.assistToggles = const AssistToggles(autoRemoveCandidates: true);
      state.resumePuzzle(testPuzzle());
      state.autoFillAllNotes();
      final board = state.puzzle!.board;
      expect(board.getCell(1, 1).candidates, contains(4));

      place(0, 2, 4);
      expect(board.getCell(0, 2).value, 4);
      expect(board.getCell(1, 1).candidates, isNot(contains(4)));

      state.undo();
      expect(board.getCell(0, 2).value, 0);
      expect(board.getCell(0, 2).candidates.toSet(), {1, 2, 4});
      expect(board.getCell(1, 1).candidates, contains(4));

      state.redo();
      expect(board.getCell(0, 2).value, 4);
      expect(board.getCell(1, 1).candidates, isNot(contains(4)));
    });

    test('undoes auto-fill notes as a single step', () {
      state.resumePuzzle(testPuzzle());
      state.autoFillAllNotes();
      state.undo();
      final board = state.puzzle!.board;
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          expect(board.getCell(r, c).candidates, isEmpty);
        }
      }
      expect(state.puzzle!.history.canUndo, isFalse);
    });
  });

  group('mistakes and conflicts', () {
    test('a placement that clashes with a peer counts as a mistake', () {
      state.resumePuzzle(testPuzzle());
      place(0, 2, 5); // 5 is already in row 0.
      expect(state.mistakeCount, 1);
      expect(state.conflicts, containsAll([(0, 2), (0, 0)]));

      state.clearCell();
      expect(state.conflicts, isEmpty);
      expect(state.mistakeCount, 1, reason: 'mistakes are never refunded');
    });

    test('a wrong but legal placement is not a mistake', () {
      state.resumePuzzle(testPuzzle());
      place(0, 2, 1); // Legal here, but the solution is 4.
      expect(state.mistakeCount, 0);
      expect(state.conflicts, isEmpty);
    });

    test('remaining counts follow placements and undo', () {
      state.resumePuzzle(testPuzzle());
      final before = state.remainingCount(4);
      place(0, 2, 4);
      expect(state.remainingCount(4), before - 1);
      state.undo();
      expect(state.remainingCount(4), before);
    });
  });

  group('hints', () {
    test('counts each layer and its strategy', () async {
      state.resumePuzzle(testPuzzle());
      state.autoFillAllNotes();

      await state.requestHint();
      expect(state.hintLayer, 1);
      expect(state.currentHintLevel, HintLevel.nudge);
      expect(state.hintCounts, {HintLevel.nudge: 1});
      final strategy = state.currentHint!.step.strategy;
      expect(state.hintStrategyCounts, {strategy: 1});
      expect(state.isHintLoading, isFalse);

      advance(10);
      await state.requestHint();
      expect(state.hintLayer, 2);
      expect(state.hintCounts, {HintLevel.nudge: 1, HintLevel.strategy: 1});
      expect(state.hintStrategyCounts, {strategy: 2});
      expect(state.totalHints, 2);
    });

    test('declining the candidate prompt shows the placement nudge', () async {
      state.resumePuzzle(testPuzzle());

      await state.requestHint();
      expect(state.showCandidatePrompt, isTrue);
      expect(state.hintLayer, 0);
      expect(state.totalHints, 0);

      state.declineCandidatePrompt();
      expect(state.showCandidatePrompt, isFalse);
      expect(state.hintLayer, 1);
      expect(state.currentHint!.step.placements, isNotEmpty);
      expect(state.hintCounts, {HintLevel.nudge: 1});
      expect(state.hintCooldownRemaining, 10);
    });

    test(
      'accepting the candidate prompt fills notes and shows a hint',
      () async {
        state.resumePuzzle(testPuzzle());
        await state.requestHint();
        await state.acceptCandidatePrompt();
        expect(state.puzzle!.board.getCell(0, 2).candidates.toSet(), {1, 2, 4});
        expect(state.hintLayer, 1);
        expect(state.hintCounts, {HintLevel.nudge: 1});
      },
    );

    test('a wrong value is hinted before any strategy', () async {
      state.resumePuzzle(testPuzzle());
      place(0, 2, 1);
      await state.requestHint();
      expect(state.currentHint!.step.strategy, StrategyType.wrongValue);
    });

    test('cooldown counts game time, not wall time', () async {
      state.resumePuzzle(testPuzzle());
      state.autoFillAllNotes();
      await state.requestHint();
      expect(state.hintCooldownRemaining, 10);

      advance(4);
      expect(state.hintCooldownRemaining, 6);

      state.togglePause();
      advance(60); // Paused: the stopwatch is stopped, so this is ignored.
      expect(state.hintCooldownRemaining, 6);

      state.togglePause();
      state.holdClock(#background);
      advance(60);
      expect(state.hintCooldownRemaining, 6);

      state.releaseClock(#background);
      advance(6);
      expect(state.hintCooldownRemaining, 0);
    });

    test('a hint for a board edited while it was computed is redone', () async {
      state.resumePuzzle(testPuzzle());
      state.autoFillAllNotes();
      final pending = state.requestHint();
      expect(state.isHintLoading, isTrue);
      place(0, 2, 1); // A wrong value, entered while the solver runs.
      await pending;
      expect(state.currentHint!.step.strategy, StrategyType.wrongValue);
    });
  });

  group('analysis', () {
    test('clears wrong cells, fills the solution and stops the clock', () {
      state.resumePuzzle(testPuzzle());
      place(0, 2, 1); // wrong
      place(0, 3, 6); // right
      state.analyzePuzzle();

      expect(state.playerFilledCount, 2);
      expect(state.wrongCellsAtAnalysis, [const Removal(0, 2, 1)]);
      expect(state.puzzle!.board.toFlatString(), solutionString);
      expect(state.puzzle!.completionType, CompletionType.analyzed);
      expect(state.isSolvedNotified, isTrue);
      expect(state.isClockRunning, isFalse);
    });

    test('recomputes the solve path for puzzles without one', () async {
      final puzzle = testPuzzle();
      expect(puzzle.solveResult, isNull);
      state.resumePuzzle(puzzle);
      place(0, 2, 1);
      state.analyzePuzzle();

      final analysis = await state.computeAnalysis();
      expect(analysis.steps.first.strategy, StrategyType.wrongValue);
      expect(analysis.steps.first.removals, [const Removal(0, 2, 1)]);
      final placed = analysis.steps.expand((s) => s.placements).length;
      expect(placed, puzzle.totalToFill);
    });
  });

  group('clock', () {
    test('resumes from the saved time and counts only running time', () {
      state.resumePuzzle(testPuzzle(), elapsedSeconds: 100);
      expect(state.elapsedSeconds, 100);
      expect(state.isClockRunning, isTrue);

      advance(5);
      expect(state.elapsedSeconds, 105);

      state.togglePause();
      expect(state.isClockRunning, isFalse);
      advance(30);
      expect(state.elapsedSeconds, 105);

      state.togglePause();
      advance(2);
      expect(state.elapsedSeconds, 107);
      expect(state.formattedTime, '01:47');
    });

    test('holds stop the clock without pausing the game', () {
      state.resumePuzzle(testPuzzle());
      state.holdClock(#background);
      state.holdClock(#sheet);
      expect(state.isClockRunning, isFalse);
      expect(state.isPaused, isFalse);

      state.releaseClock(#background);
      expect(state.isClockRunning, isFalse, reason: 'one hold remains');
      state.releaseClock(#sheet);
      expect(state.isClockRunning, isTrue);
    });

    test('whileClockHeld releases the hold when the action finishes', () async {
      state.resumePuzzle(testPuzzle());
      final sheet = Completer<bool>();
      final result = state.whileClockHeld(() => sheet.future);
      expect(state.isClockRunning, isFalse);
      sheet.complete(true);
      expect(await result, isTrue);
      expect(state.isClockRunning, isTrue);
    });

    test('elapsed time is exact, not the last one-second tick', () {
      state.resumePuzzle(testPuzzle(), elapsedSeconds: 10);
      stopwatch.advance(const Duration(milliseconds: 2900));
      expect(state.elapsed, const Duration(milliseconds: 12900));
      expect(state.elapsedSeconds, 12);
    });

    test('stops when the puzzle is solved', () {
      state.resumePuzzle(testPuzzle());
      final initial = state.puzzle!.initialBoard;
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          if (initial.getCell(r, c).isGiven) continue;
          advance(1);
          place(r, c, solutionAt(r, c));
        }
      }
      expect(state.isSolved, isTrue);
      expect(state.isClockRunning, isFalse);
      final solvedAt = state.elapsedSeconds;
      advance(100);
      expect(state.elapsedSeconds, solvedAt);
      expect(solvedAt, state.puzzle!.totalToFill);

      // Finished means finished: no undo, no erasing.
      state.undo();
      state.clearCellAt(0, 2);
      expect(state.isSolved, isTrue);
      expect(state.isClockRunning, isFalse);
    });
  });

  group('generation', () {
    test('a puzzle generated after dispose is dropped', () async {
      final generated = Completer<Puzzle?>();
      state = GameState(
        stopwatch: stopwatch,
        puzzleSource: (_) => generated.future,
      );
      final pending = state.newGame(Difficulty.beginner);
      state.dispose();
      disposed = true;
      generated.complete(testPuzzle());

      await pending; // Would throw if it notified a disposed notifier.
      expect(state.puzzle, isNull);
      expect(stopwatch.isRunning, isFalse);
    });

    test('a slow generation does not replace a newer game', () async {
      final first = Completer<Puzzle?>();
      final second = Completer<Puzzle?>();
      final queue = [first, second];
      state = GameState(
        stopwatch: stopwatch,
        puzzleSource: (_) => queue.removeAt(0).future,
      );

      final firstGame = state.newGame(Difficulty.beginner);
      final secondGame = state.newGame(Difficulty.beginner);
      final newer = testPuzzle();
      second.complete(newer);
      await secondGame;
      first.complete(testPuzzle());
      await firstGame;

      expect(state.puzzle, same(newer));
    });

    test('retries once, then reports failure', () async {
      var calls = 0;
      state = GameState(
        stopwatch: stopwatch,
        puzzleSource: (_) async {
          calls++;
          return null;
        },
      );
      await state.newGame(Difficulty.master);
      expect(calls, 2);
      expect(state.error, isNotNull);
      expect(state.isClockRunning, isFalse);
    });
  });

  group('color marks', () {
    setUp(() => state.resumePuzzle(testPuzzle()));

    test('digits choose colors in color mode instead of placing', () {
      state.toggleColorMode();
      expect(state.isColorMode, isTrue);
      place(0, 2, 3);
      expect(state.puzzle!.board.getCell(0, 2).isEmpty, isTrue);
      expect(state.puzzle!.colorAt(0, 2), 3);
    });

    test('choosing the same color again clears it; 0 removes', () {
      state.toggleColorMode();
      state.selectCell(4, 4);
      state.chooseColor(2);
      state.chooseColor(2);
      expect(state.puzzle!.colorAt(4, 4), 0);
      state.chooseColor(5);
      state.clearCell();
      expect(state.puzzle!.colorAt(4, 4), 0);
    });

    test('with no cell selected a color paints every tapped cell', () {
      state.toggleColorMode();
      state.chooseColor(4);
      expect(state.activeColor, 4);
      state.selectCell(0, 0); // a given: colors go on any cell
      state.selectCell(8, 8);
      expect(state.puzzle!.colorAt(0, 0), 4);
      expect(state.puzzle!.colorAt(8, 8), 4);
      expect(state.selectedRow, isNull);
    });

    test('undo and redo color changes; clear all is one step', () {
      state.toggleColorMode();
      state.chooseColor(1);
      state.selectCell(0, 2);
      state.selectCell(1, 1);
      state.clearAllColors();
      expect(state.puzzle!.hasColors, isFalse);

      state.undo();
      expect(state.puzzle!.colorAt(0, 2), 1);
      expect(state.puzzle!.colorAt(1, 1), 1);
      state.undo();
      expect(state.puzzle!.colorAt(1, 1), 0);
      expect(state.puzzle!.colorAt(0, 2), 1);
      state.redo();
      expect(state.puzzle!.colorAt(1, 1), 1);
      // Values were never touched.
      expect(state.puzzle!.board.getCell(1, 1).isEmpty, isTrue);
    });

    test('notes mode and color mode exclude each other', () {
      state.toggleColorMode();
      state.chooseColor(3);
      state.togglePencilMode();
      expect(state.isColorMode, isFalse);
      expect(state.activeColor, isNull);
      state.toggleColorMode();
      expect(state.isPencilMode, isFalse);
    });

    test('a finished puzzle takes no colors', () {
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          if (state.puzzle!.board.getCell(r, c).isEmpty) {
            place(r, c, solutionAt(r, c));
          }
        }
      }
      expect(state.isSolved, isTrue);
      state.toggleColorMode();
      expect(state.isColorMode, isFalse);
    });
  });
}
