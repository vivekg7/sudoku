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
  while (true) {
    final puzzle = generator.generate(difficulty);
    if (puzzle != null) return puzzle;
  }
}
