import 'package:sudoku_core/sudoku_core.dart';

/// A well-known easy puzzle and its unique solution.
const puzzleString =
    '530070000600195000098000060800060003400803001700020006'
    '060000280000419005000080079';
const solutionString =
    '534678912672195348198342567859761423426853791713924856'
    '961537284287419635345286179';

/// A fresh, unplayed [Puzzle] built from [puzzleString]. Like resumed and
/// scanned puzzles it carries no cached solve path unless [withSolve] is set.
Puzzle testPuzzle({bool withSolve = false}) {
  final initial = Board.fromString(puzzleString);
  return Puzzle(
    initialBoard: initial,
    solution: Board.fromString(solutionString),
    board: initial.clone(),
    difficulty: Difficulty.beginner,
    solveResult: withSolve ? Solver().solve(initial) : null,
  );
}

/// The solution value of row [r], column [c].
int solutionAt(int r, int c) => int.parse(solutionString[r * 9 + c]);

/// A [Stopwatch] whose time only moves when the test calls [advance].
class FakeStopwatch implements Stopwatch {
  Duration _elapsed = Duration.zero;
  bool _running = false;

  /// Moves time forward by [d], but only while the stopwatch is running,
  /// exactly like wall-clock time would.
  void advance(Duration d) {
    if (_running) _elapsed += d;
  }

  @override
  Duration get elapsed => _elapsed;

  @override
  int get elapsedMicroseconds => _elapsed.inMicroseconds;

  @override
  int get elapsedMilliseconds => _elapsed.inMilliseconds;

  @override
  int get elapsedTicks => _elapsed.inMicroseconds;

  @override
  int get frequency => Duration.microsecondsPerSecond;

  @override
  bool get isRunning => _running;

  @override
  void reset() => _elapsed = Duration.zero;

  @override
  void start() => _running = true;

  @override
  void stop() => _running = false;
}
