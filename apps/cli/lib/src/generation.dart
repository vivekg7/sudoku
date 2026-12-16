import 'dart:isolate';
import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

/// Generates a puzzle at [difficulty] on a background isolate, retrying
/// until the generator succeeds.
///
/// Master puzzles can take seconds. Doing it off the main isolate keeps the
/// UI responsive meanwhile: the screen can redraw on resize, and Ctrl-C
/// (delivered as a signal event on the main isolate) still works.
Future<Puzzle> generatePuzzle(Difficulty difficulty) =>
    Isolate.run(() => generatePuzzleSync(difficulty));

/// [generatePuzzle] on the current isolate, for classic mode.
Puzzle generatePuzzleSync(Difficulty difficulty) {
  final generator = PuzzleGenerator(random: Random());
  // Each call already makes many attempts and practically always succeeds;
  // the bound only keeps a regression from spinning forever.
  for (var call = 0; call < 10; call++) {
    final puzzle = generator.generate(difficulty);
    if (puzzle != null) return puzzle;
  }
  throw StateError('Could not generate a ${difficulty.label} puzzle');
}
