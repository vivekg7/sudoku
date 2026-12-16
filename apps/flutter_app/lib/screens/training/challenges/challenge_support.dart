import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../../../services/training_storage_service.dart';

/// Builds a challenge from a request, off the UI thread by default.
///
/// Returns null when no suitable challenge turned up within the generator's
/// attempt budget. Screens take one of these so tests can swap in a
/// synchronous or scripted generator.
typedef ChallengeGenerator<R, C> = Future<C?> Function(R request);

/// Runs [generate] in a background isolate.
///
/// Generating and solving a puzzle takes from a few milliseconds (Beginner)
/// to well over a second (a run of failed Master attempts). Done on the UI
/// thread, that froze the loading spinner and ate into timed rounds.
Future<C?> generateInBackground<R, C>(C? Function(R) generate, R request) =>
    compute(generate, request, debugLabel: 'training challenge');

/// Holds the challenge being generated for the next round.
///
/// Screens ask for round N+1 as soon as round N is on screen, so the player
/// rarely waits between rounds.
class ChallengePrefetcher<C> {
  Future<C?> Function()? _generate;
  Future<C?>? _pending;

  /// Starts generating the next challenge with [generate].
  void prefetch(Future<C?> Function() generate) {
    _generate = generate;
    _pending = generate();
  }

  /// Starts the last [prefetch] over, e.g. after it came back empty.
  void retry() {
    final generate = _generate;
    if (generate != null) _pending = generate();
  }

  /// Waits for the prefetched challenge, retrying up to [retries] times
  /// if generation gave up. Null when every attempt failed.
  Future<C?> take({int retries = 2}) async {
    final generate = _generate;
    final pending = _pending;
    _pending = null;
    if (generate == null || pending == null) return null;
    var challenge = await pending;
    for (var i = 0; challenge == null && i < retries; i++) {
      challenge = await generate();
    }
    return challenge;
  }
}

/// Applies a solver step to [board]: places values (clearing that value from
/// peers' candidates) and removes eliminated candidates.
void applyStep(Board board, SolveStep step) {
  for (final p in step.placements) {
    board.getCell(p.row, p.col).setValue(p.value);
    for (final peer in board.peers(p.row, p.col)) {
      peer.removeCandidate(p.value);
    }
  }
  for (final e in step.eliminations) {
    board.getCell(e.row, e.col).removeCandidate(e.value);
  }
}

/// The cells of a house.
Set<(int, int)> houseCells(HouseType type, int index) => switch (type) {
  HouseType.box => {
    for (var r = (index ~/ 3) * 3; r < (index ~/ 3) * 3 + 3; r++)
      for (var c = (index % 3) * 3; c < (index % 3) * 3 + 3; c++) (r, c),
  },
  HouseType.row => {for (var c = 0; c < 9; c++) (index, c)},
  HouseType.column => {for (var r = 0; r < 9; r++) (r, index)},
};

/// "Box 5", "Row 2", "Column 9".
String houseLabel(HouseType type, int index) => switch (type) {
  HouseType.box => 'Box ${index + 1}',
  HouseType.row => 'Row ${index + 1}',
  HouseType.column => 'Column ${index + 1}',
};

/// The board's values as a 9x9 grid (0 = empty).
List<List<int>> snapshotValues(Board board) =>
    List.generate(9, (r) => List.generate(9, (c) => board.getCell(r, c).value));

/// Which cells are givens, as a 9x9 grid.
List<List<bool>> snapshotGivens(Board board) => List.generate(
  9,
  (r) => List.generate(9, (c) => board.getCell(r, c).isGiven),
);

/// Each cell's candidates, row-major (81 sets; empty for filled cells).
List<Set<int>> snapshotCandidates(Board board) => List.generate(81, (i) {
  final cell = board.getCell(i ~/ 9, i % 9);
  return cell.isEmpty ? cell.candidates.toList().toSet() : <int>{};
});

/// A step chosen for a strategy game, with the board as it stood just
/// before that step.
typedef PracticeStep = ({Board board, SolveStep step});

/// Finds a solver step for Spot the Pattern or Candidate Killer.
///
/// Generates puzzles at one of [difficulties], solves them, and walks the
/// solve path for the first step [accepts] that also passes repetition
/// avoidance (not among [recent]) and frequency balancing (not seen more than
/// one above the average in [counts]). Both rules relax for the last five of
/// [attempts] puzzles. If that fails, a second pass of [attempts] puzzles
/// takes the first step [acceptsRelaxed] allows. Null when both run dry.
PracticeStep? findPracticeStep({
  required Random random,
  required List<Difficulty> difficulties,
  required bool Function(SolveStep step) accepts,
  required bool Function(SolveStep step) acceptsRelaxed,
  List<StrategyType> recent = const [],
  Map<StrategyType, int> counts = const {},
  int attempts = 30,
}) {
  final generator = PuzzleGenerator(random: random);
  final solver = Solver();
  final avgCount = counts.isEmpty
      ? 0
      : counts.values.reduce((a, b) => a + b) / counts.length;

  bool isGuess(SolveStep s) =>
      s.strategy == StrategyType.backtracking ||
      s.strategy == StrategyType.wrongValue;

  for (var attempt = 0; attempt < attempts; attempt++) {
    final puzzle = generator.generate(
      difficulties[random.nextInt(difficulties.length)],
    );
    if (puzzle == null) continue;
    final result = solver.solve(puzzle.initialBoard);
    if (!result.isSolved) continue;
    if (result.steps.any((s) => s.strategy == StrategyType.backtracking)) {
      continue;
    }

    final board = puzzle.initialBoard.clone();
    computeCandidates(board);
    final strict = attempt < attempts - 5;
    for (final step in result.steps) {
      final skip =
          isGuess(step) ||
          !accepts(step) ||
          (strict && recent.contains(step.strategy)) ||
          (strict && (counts[step.strategy] ?? 0) > avgCount + 1);
      if (!skip) return (board: board, step: step);
      applyStep(board, step);
    }
  }

  for (var attempt = 0; attempt < attempts; attempt++) {
    final puzzle = generator.generate(
      difficulties[random.nextInt(difficulties.length)],
    );
    if (puzzle == null) continue;
    final result = solver.solve(puzzle.initialBoard);
    if (!result.isSolved) continue;

    final board = puzzle.initialBoard.clone();
    computeCandidates(board);
    for (final step in result.steps) {
      if (!isGuess(step) && acceptsRelaxed(step)) {
        return (board: board, step: step);
      }
      applyStep(board, step);
    }
  }
  return null;
}

/// Adds [strategy] to a run's history the way the strategy games track it:
/// the last three strategies, and a count per strategy.
({List<StrategyType> recent, Map<StrategyType, int> counts}) recordStrategy(
  List<StrategyType> recent,
  Map<StrategyType, int> counts,
  StrategyType strategy,
) {
  final nextRecent = [...recent, strategy];
  if (nextRecent.length > 3) nextRecent.removeAt(0);
  return (
    recent: nextRecent,
    counts: {...counts, strategy: (counts[strategy] ?? 0) + 1},
  );
}
