import 'package:cli/src/hint_ladder.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

const _givens =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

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
  );
}

void main() {
  late DateTime now;
  late HintLadder ladder;
  late Puzzle puzzle;
  var fills = 0;

  HintStep request() => ladder.request(
    puzzle,
    fillCandidates: () {
      fills++;
      computeCandidates(puzzle.board);
    },
  );

  void wait(int seconds) => now = now.add(Duration(seconds: seconds));

  setUp(() {
    now = DateTime(2026, 12, 16);
    ladder = HintLadder(clock: () => now);
    puzzle = _puzzle();
    fills = 0;
  });

  test('shows the nudge at once', () {
    expect(request(), HintStep.shown);
    expect(ladder.layer, 1);
    expect(ladder.level, HintLevel.nudge);
    expect(ladder.text, isNotEmpty);
    expect(ladder.counts, {HintLevel.nudge: 1});
  });

  test('fills candidates when the hint needs them', () {
    request();
    expect(fills, 1);
  });

  test('holds the strategy back for 10 seconds', () {
    request();
    expect(request(), HintStep.coolingDown);
    expect(ladder.cooldownRemaining, 10);
    expect(ladder.footer(), 'Keep thinking: more help in 10s.');
    wait(9);
    expect(request(), HintStep.coolingDown);
    expect(ladder.cooldownRemaining, 1);
    wait(1);
    expect(ladder.footer(), 'Press h to see which strategy applies.');
    expect(request(), HintStep.shown);
    expect(ladder.level, HintLevel.strategy);
    // Asking during the cooldown is not counted as a hint.
    expect(ladder.counts, {HintLevel.nudge: 1, HintLevel.strategy: 1});
  });

  test('holds the answer back for 15 seconds, then asks to confirm', () {
    request();
    wait(10);
    request();
    wait(14);
    expect(request(), HintStep.coolingDown);
    ladder.revealAnswer(); // Ignored while cooling down.
    expect(ladder.layer, 2);
    wait(1);
    expect(ladder.footer(), 'Press h to reveal the answer.');
    expect(request(), HintStep.needsConfirmation);
    expect(ladder.layer, 2, reason: 'nothing shown until confirmed');
    ladder.revealAnswer();
    expect(ladder.layer, 3);
    expect(ladder.level, HintLevel.answer);
    expect(ladder.total, 3);
  });

  test('starts a fresh hint after the answer', () {
    request();
    wait(10);
    request();
    wait(15);
    request();
    ladder.revealAnswer();
    expect(ladder.footer(), contains('next step'));
    expect(request(), HintStep.shown);
    expect(ladder.layer, 1);
  });

  test('reset drops the hint but keeps the counts', () {
    request();
    ladder.reset();
    expect(ladder.hint, isNull);
    expect(ladder.footer(), isNull);
    expect(ladder.cooldownRemaining, 0);
    expect(request(), HintStep.shown);
    expect(ladder.counts, {HintLevel.nudge: 2});
  });

  test('continues the counts of a saved game', () {
    final restored = HintLadder(
      clock: () => now,
      counts: {HintLevel.nudge: 4},
      strategyCounts: {StrategyType.nakedSingle: 4},
    );
    expect(restored.total, 4);
  });

  test('points out a wrong value using the solution', () {
    request();
    ladder.reset();
    // Put a wrong digit in an empty cell (R1C3 is 4 in the solution).
    puzzle.board.getCell(0, 2).setValue(1);
    expect(request(), HintStep.shown);
    expect(ladder.hint!.step.involvedCells, contains((row: 0, col: 2)));
  });
}
