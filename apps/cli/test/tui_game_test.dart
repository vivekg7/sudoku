import 'dart:async';
import 'dart:io';

import 'package:cli/src/input_handler.dart';
import 'package:cli/src/terminal.dart';
import 'package:cli/src/tui_game.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

const _givens =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

/// Swallows everything the game draws.
class _Discard implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<void> close() async {}
}

Puzzle _puzzle() {
  final board = Board.fromString(_givens);
  final result = Solver().solve(board);
  final solution = board.clone();
  for (final step in result.steps) {
    for (final p in step.placements) {
      solution.getCell(p.row, p.col).setValue(p.value);
    }
  }
  return Puzzle(
    initialBoard: board,
    solution: solution,
    board: board.clone(),
    difficulty: Difficulty.easy,
    solveResult: result,
  );
}

void main() {
  late StreamController<List<int>> keys;
  late InputHandler input;
  late Terminal terminal;

  setUp(() {
    keys = StreamController<List<int>>();
    input = InputHandler(source: keys.stream)..start();
    terminal = Terminal(output: IOSink(_Discard()));
  });

  tearDown(() => input.stop());

  Future<void> play(TuiGame game, String typed) async {
    final done = game.run();
    keys.add(typed.codeUnits);
    await done.timeout(const Duration(seconds: 5));
  }

  test('quitting twice in one read finishes once', () async {
    // Both "q y" pairs are parsed before the game stops listening.
    await play(TuiGame(_puzzle(), terminal: terminal, input: input), 'qyqy');
  });

  test('Ctrl-C asks first, and a second Ctrl-C confirms', () async {
    final puzzle = _puzzle();
    await play(TuiGame(puzzle, terminal: terminal, input: input), '\x03\x03');
    expect(puzzle.isSolved, isFalse);
  });

  test('any key after revealing the solution ends the game once', () async {
    final puzzle = _puzzle();
    await play(TuiGame(puzzle, terminal: terminal, input: input), 'xyab');
    expect(puzzle.isSolved, isTrue);
    expect(puzzle.completionType, CompletionType.analyzed);
  });

  test('a revealed solution is not counted as solved', () async {
    final puzzle = _puzzle();
    final game = TuiGame(puzzle, terminal: terminal, input: input);
    await play(game, 'xya');
    expect(game.toGameStats().completed, isFalse);
  });

  test('analyzing twice in one read finishes once', () async {
    final puzzle = _puzzle();
    final game = TuiGame(puzzle, terminal: terminal, input: input);
    await play(game, '!y!y');
    expect(game.analysis, isNotNull);
  });

  test('restores a saved game\'s hint and mistake counts', () {
    final game = TuiGame(
      _puzzle(),
      terminal: terminal,
      input: input,
      hintsByLevel: {HintLevel.nudge: 2},
      mistakeCount: 3,
    );
    final stats = game.toGameStats();
    expect(stats.hintsByLevel, {HintLevel.nudge: 2});
    expect(stats.mistakeCount, 3);
  });
}
