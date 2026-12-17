import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/game_screen.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/state/game_state.dart';
import 'package:sudoku/theme/app_theme.dart';
import 'package:sudoku/widgets/board_widget.dart';
import 'package:sudoku/widgets/number_pad.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../helpers/fixtures.dart';
import '../helpers/services.dart';

void main() {
  usePathProviderSandbox();

  /// The storage of the last [pumpGame].
  late StorageService gameStorage;

  /// Pumps a [GameScreen] resuming [testPuzzle] in a window of [size]
  /// logical pixels, and returns its [GameState].
  Future<GameState> pumpGame(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    double textScale = 1.0,
    BoardLayout layout = BoardLayout.circular,
  }) async {
    final (StorageService storage, SettingsService settings) =
        await initServices(tester);
    gameStorage = storage;
    settings.setAnimationsEnabled(false);
    settings.setBoardLayout(layout);

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Colors.blue, Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: GameScreen(
          difficulty: Difficulty.beginner,
          storage: storage,
          settings: settings,
          resumeEntry: PuzzleEntry(id: 'test', puzzle: testPuzzle()),
        ),
      ),
    );
    await tester.pump();
    return tester.widget<NumberPad>(find.byType(NumberPad)).gameState;
  }

  group('accessibility', () {
    testWidgets('cells announce position, value and state', (tester) async {
      final handle = tester.ensureSemantics();
      final state = await pumpGame(tester);

      expect(
        find.bySemanticsLabel('Row 1, column 1, 5, given'),
        findsOneWidget,
      );
      final empty = find.bySemanticsLabel('Row 1, column 3, empty');
      expect(empty, findsOneWidget);
      expect(
        tester.getSemantics(empty),
        isSemantics(isButton: true, isSelected: false, hasTapAction: true),
      );

      await tester.tap(empty);
      await tester.pump();
      expect(state.selectedRow, 0);
      expect(state.selectedCol, 2);
      expect(
        tester.getSemantics(empty),
        isSemantics(isButton: true, isSelected: true, hasTapAction: true),
      );

      // Notes and conflicts are spoken too.
      state.togglePencilMode();
      state.enterValue(1);
      state.enterValue(4);
      await tester.pump();
      expect(
        find.bySemanticsLabel('Row 1, column 3, empty, notes 1 4'),
        findsOneWidget,
      );
      state.togglePencilMode();
      state.enterValue(5);
      await tester.pump();
      expect(
        find.bySemanticsLabel('Row 1, column 3, 5, conflict'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('pad buttons have names', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGame(tester);

      for (final label in ['Undo', 'Redo', 'Notes', 'Erase', 'Hint']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      final seven = find.bySemanticsLabel('7');
      expect(seven, findsOneWidget);
      expect(
        tester.getSemantics(seven),
        isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('the hint button can be held through a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final state = await pumpGame(tester);
      final hint = find.bySemanticsLabel('Hint');
      expect(tester.getSemantics(hint), isSemantics(hasLongPressAction: true));

      tester.semantics.longPress(find.semantics.byLabel('Hint'));
      await tester.pump(); // The hold animation starts on this frame.
      await tester.pump(const Duration(milliseconds: 750));
      expect(_hintRequested(state), isFalse, reason: 'still holding');

      await tester.pump(const Duration(milliseconds: 800));
      expect(_hintRequested(state), isTrue);
      await _finishHint(tester, state);
      expect(state.showCandidatePrompt, isTrue);
      handle.dispose();
    });

    testWidgets('pad and controls survive 2x text', (tester) async {
      for (final layout in BoardLayout.values) {
        await pumpGame(tester, textScale: 2.0, layout: layout);
        expect(tester.takeException(), isNull, reason: layout.name);
      }
    });
  });

  group('layout', () {
    testWidgets('portrait stacks the board above the controls', (tester) async {
      await pumpGame(tester, size: const Size(400, 800));
      final board = tester.getRect(find.byType(BoardWidget));
      final pad = tester.getRect(find.byType(NumberPad));
      expect(pad.top, greaterThanOrEqualTo(board.bottom));
    });

    testWidgets('landscape puts the controls beside the board', (tester) async {
      await pumpGame(tester, size: const Size(1280, 720));
      final board = tester.getRect(find.byType(BoardWidget));
      final pad = tester.getRect(find.byType(NumberPad));
      expect(pad.left, greaterThanOrEqualTo(board.right));
      expect(board.height, greaterThan(560), reason: 'board fills the height');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a short landscape window still fits', (tester) async {
      await pumpGame(tester, size: const Size(900, 420));
      expect(tester.takeException(), isNull);
      final board = tester.getRect(find.byType(BoardWidget));
      final pad = tester.getRect(find.byType(NumberPad));
      expect(pad.left, greaterThanOrEqualTo(board.right));
    });
  });

  group('keyboard', () {
    testWidgets('arrows, digits, Escape and Space', (tester) async {
      final state = await pumpGame(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect((state.selectedRow, state.selectedCol), (3, 4));
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect((state.selectedRow, state.selectedCol), (0, 5));
      await tester.sendKeyEvent(LogicalKeyboardKey.digit8);
      expect(state.puzzle!.board.getCell(0, 5).value, 8);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(state.selectedRow, isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(state.isPaused, isTrue);
      expect(find.text('Paused'), findsOneWidget);

      // The paused view has no board, but Space still resumes.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(state.isPaused, isFalse);
    });

    testWidgets('holding H takes a hint; a short press does not', (
      tester,
    ) async {
      final state = await pumpGame(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyH);
      await tester.pump(); // The hold animation starts on this frame.
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyH);
      await tester.pump(const Duration(seconds: 2));
      expect(_hintRequested(state), isFalse);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyH);
      expect(_hintRequested(state), isTrue);
      await _finishHint(tester, state);
      // No notes yet, so the hint first offers to fill them.
      expect(state.showCandidatePrompt, isTrue);
    });
  });

  group('clock', () {
    testWidgets('stops in the background without pausing', (tester) async {
      final state = await pumpGame(tester);
      expect(state.isClockRunning, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(state.isClockRunning, isFalse);
      expect(state.isPaused, isFalse);
      expect(find.text('Paused'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(state.isClockRunning, isTrue);
    });

    testWidgets('stops while a confirmation sheet is open', (tester) async {
      final state = await pumpGame(tester);
      await tester.tap(find.byTooltip('Analyze'));
      await tester.pumpAndSettle();
      expect(find.text('Analyze this puzzle?'), findsOneWidget);
      expect(state.isClockRunning, isFalse);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.isClockRunning, isTrue);
    });
  });

  group('autosave', () {
    testWidgets('a move is saved shortly after, without leaving', (
      tester,
    ) async {
      final state = await pumpGame(tester);
      final (row, col) = _firstEmptyCell(state);

      state.selectCell(row, col);
      await tester.pump(const Duration(seconds: 2));
      expect(
        gameStorage.puzzles.load('test'),
        isNull,
        reason: 'selecting a cell is not a move',
      );

      state.enterValue(5);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        gameStorage.puzzles.load('test'),
        isNull,
        reason: 'saves wait for play to pause',
      );
      await tester.pump(const Duration(seconds: 1));
      final saved = gameStorage.puzzles.load('test');
      expect(saved, isNotNull);
      expect(saved!.puzzle.board.getCell(row, col).value, 5);
    });
  });

  testWidgets('analyzing a resumed puzzle opens the analysis', (tester) async {
    final state = await pumpGame(tester);
    expect(state.puzzle!.solveResult, isNull);

    await tester.tap(find.byTooltip('Analyze'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyze'));
    await tester.pump();
    // The solve runs in a background isolate.
    for (
      var i = 0;
      i < 200 && find.text('Puzzle Analysis').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Puzzle Analysis'), findsOneWidget);
    expect(find.text('Step-by-Step Solution'), findsOneWidget);
  });
}

/// The first cell the player can fill.
(int, int) _firstEmptyCell(GameState state) {
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      if (state.puzzle!.board.getCell(r, c).isEmpty) return (r, c);
    }
  }
  throw StateError('board is full');
}

/// Whether a hint has been asked for: still computing, or already showing.
bool _hintRequested(GameState state) =>
    state.isHintLoading || state.showCandidatePrompt || state.hintLayer > 0;

/// Waits, in real time, for the background hint computation to finish.
Future<void> _finishHint(WidgetTester tester, GameState state) async {
  for (var i = 0; i < 200 && state.isHintLoading; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}
