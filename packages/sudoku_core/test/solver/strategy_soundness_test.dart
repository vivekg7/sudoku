import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

import 'puzzle_states.dart';

/// Soundness: no strategy may ever place a wrong digit or remove the
/// right one. Every intermediate state of seeded random minimal puzzles
/// (which have exactly one solution) is fed to every strategy, and each
/// step it returns is checked against the solution.
///
/// A wrong step here means a hint that teaches a false deduction, and a
/// solve path that grades the puzzle on a technique it never needed.
void main() {
  test('no strategy contradicts the solution (quick)', () {
    _checkSoundness(puzzles: 30, seed: 42);
  });

  test(
    'no strategy contradicts the solution (extended)',
    () => _checkSoundness(puzzles: 600, seed: 2024),
    tags: 'slow',
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

void _checkSoundness({required int puzzles, required int seed}) {
  final fired = <String, int>{for (final name in allStrategies.keys) name: 0};
  final failures = <String>[];

  forEachSolveState(puzzles, seed, (state, solution) {
    for (final MapEntry(key: name, value: strategy) in allStrategies.entries) {
      final step = strategy.apply(state);
      if (step == null) continue;
      fired[name] = fired[name]! + 1;
      if (!isConsistent(step, solution) && failures.length < 5) {
        failures.add(
          '$name: $step\n'
          '  values ${state.toFlatString()}\n'
          '  candidates ${_candidates(state)}\n'
          '  solution $solution',
        );
      }
    }
  });

  expect(failures, isEmpty, reason: failures.join('\n'));

  // Guard against a vacuous pass: the puzzles must be hard enough that
  // the chain and wing strategies actually get exercised.
  for (final name in ['XY-Wing', 'Simple Coloring', 'X-Chain', 'AIC']) {
    expect(fired[name], greaterThan(0), reason: '$name never fired');
  }
}

/// Candidates of the empty cells in row-major order, in the format
/// `boardFromState` reads, so a failure can be pasted into a unit test.
String _candidates(Board board) => [
  for (var i = 0; i < 81; i++)
    if (board.getCell(i ~/ 9, i % 9).isEmpty)
      board.getCell(i ~/ 9, i % 9).candidates.join(),
].join(' ');
