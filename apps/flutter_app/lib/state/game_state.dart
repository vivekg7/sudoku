import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';

/// Produces a puzzle for a difficulty, or null when generation gave up.
typedef PuzzleSource = Future<Puzzle?> Function(Difficulty difficulty);

class GameState extends ChangeNotifier {
  /// [stopwatch] and [puzzleSource] exist so tests can drive the clock and
  /// puzzle generation; the app uses the defaults.
  GameState({Stopwatch? stopwatch, PuzzleSource? puzzleSource})
    : _stopwatch = stopwatch ?? Stopwatch(),
      _puzzleSource = puzzleSource ?? _generateInBackground;

  final PuzzleSource _puzzleSource;
  Puzzle? _puzzle;
  int? _selectedRow;
  int? _selectedCol;
  int? _activeNumber;
  bool _isPencilMode = false;
  bool _isEraseMode = false;

  /// Color mode: the number pad shows color swatches, and digits mean
  /// colors (see [Puzzle.cellColors]).
  bool _isColorMode = false;

  /// In color mode with no cell selected: the color that tapping a cell
  /// paints (1 to [Puzzle.colorCount]), 0 to remove colors, or null.
  int? _activeColor;
  bool _isPaused = false;
  bool _isSolvedNotified = false;
  bool _disposed = false;

  /// Bumped by every [newGame] / [resumePuzzle] so a generation that finishes
  /// after a newer game started is dropped.
  int _loadToken = 0;

  // -- Clock --
  //
  // Game time is the stopwatch plus the seconds carried over from a saved
  // game. The stopwatch only runs while the player can actually play: not
  // while paused, not while a hold is active (app in the background, a
  // confirmation sheet open), and not once the puzzle is finished.
  final Stopwatch _stopwatch;
  int _elapsedOffset = 0;
  final Set<Object> _clockHolds = {};
  Timer? _ticker;
  final ValueNotifier<int> _clock = ValueNotifier(0);

  // Board-derived caches, cleared by [_boardChanged].
  int _boardVersion = 0;
  Set<(int, int)>? _conflictsCache;
  List<int>? _digitCountsCache;

  // Hint state.
  HintGenerator _hintGen = HintGenerator();
  Hint? _currentHint;
  int _hintLayer = 0; // 0 = none, 1 = nudge, 2 = strategy, 3 = answer
  bool _hintLoading = false;

  /// Game-clock second at which the current hint layer was shown. Cooldowns
  /// count game time, so pausing or backgrounding does not skip them.
  int? _hintShownAtSecond;
  final Map<HintLevel, int> _hintCounts = {};
  final Map<StrategyType, int> _hintStrategyCounts = {};
  int _mistakeCount = 0;
  bool _showCandidatePrompt = false;
  Hint? _pendingPlacementHint;

  /// Cooldown seconds: nudge -> strategy.
  static const int _cooldownNudge = 10;

  /// Cooldown seconds: strategy -> answer.
  static const int _cooldownStrategy = 15;

  /// Maximum hint layer allowed (0 = disabled, 1 = nudge, 2 = strategy, 3 = all).
  int maxHintLayer = 3;

  /// Whether pencil notes are allowed.
  bool notesEnabled = true;

  /// Individual visual-aid toggles.
  AssistToggles assistToggles = AssistToggles.allOn;

  Puzzle? get puzzle => _puzzle;
  int? get selectedRow => _selectedRow;
  int? get selectedCol => _selectedCol;
  int? get activeNumber => _activeNumber;
  bool get isPencilMode => _isPencilMode;
  bool get isEraseMode => _isEraseMode;
  bool get isColorMode => _isColorMode;
  int? get activeColor => _activeColor;
  bool get isPaused => _isPaused;
  bool get isPlaying => _puzzle != null && !_puzzle!.isSolved;
  bool get isSolved => _puzzle?.isSolved ?? false;
  String? _error;
  String? get error => _error;

  // Hint getters.
  Hint? get currentHint => _currentHint;
  int get hintLayer => _hintLayer;
  String? get hintText {
    if (_currentHint == null || _hintLayer == 0) return null;
    return _currentHint!.textForLevel(HintLevel.values[_hintLayer - 1]);
  }

  HintLevel? get currentHintLevel =>
      _hintLayer > 0 ? HintLevel.values[_hintLayer - 1] : null;
  Map<HintLevel, int> get hintCounts => Map.unmodifiable(_hintCounts);
  Map<StrategyType, int> get hintStrategyCounts =>
      Map.unmodifiable(_hintStrategyCounts);
  int get totalHints => _hintCounts.values.fold(0, (s, c) => s + c);
  int get mistakeCount => _mistakeCount;

  /// Whether a hint is being computed in the background.
  bool get isHintLoading => _hintLoading;

  /// Seconds of game time remaining before the next hint layer can be
  /// requested. Listen to [clock] to follow the countdown.
  int get hintCooldownRemaining {
    if (_hintShownAtSecond == null ||
        _hintLayer == 0 ||
        _hintLayer >= maxHintLayer) {
      return 0;
    }
    final cooldown = _hintLayer == 1 ? _cooldownNudge : _cooldownStrategy;
    final waited = elapsedSeconds - _hintShownAtSecond!;
    return (cooldown - waited).clamp(0, cooldown);
  }

  /// Whether the next hint layer would be the answer (layer 3).
  bool get nextHintIsAnswer => _hintLayer == 2 && maxHintLayer >= 3;

  /// Whether the "fill candidates?" prompt is showing.
  bool get showCandidatePrompt => _showCandidatePrompt;

  /// Whether the solved state has been shown to the user.
  bool get isSolvedNotified => _isSolvedNotified;
  void markSolvedNotified() => _isSolvedNotified = true;

  // -- Clock --

  /// Exact game time, including the part of the current second.
  Duration get elapsed =>
      Duration(seconds: _elapsedOffset) + _stopwatch.elapsed;

  /// Whole seconds of game time, computed on demand (not the last tick).
  int get elapsedSeconds => elapsed.inSeconds;

  // Kept for [toGameStats], which reads the solve time from here.
  int get _elapsedSeconds => elapsedSeconds;

  /// Game time in whole seconds, notifying once per second while the clock
  /// runs. Listen to this instead of the whole [GameState] to show a timer:
  /// the per-second tick does not rebuild the board.
  ValueListenable<int> get clock => _clock;

  /// Whether game time is currently advancing.
  bool get isClockRunning => _stopwatch.isRunning;

  bool get _clockShouldRun =>
      !_disposed &&
      _puzzle != null &&
      !_puzzle!.isSolved &&
      !_isPaused &&
      _clockHolds.isEmpty;

  /// Stops the clock until [releaseClock] is called with the same [token],
  /// without showing the pause screen. Used while the app is in the
  /// background and while a confirmation sheet covers the board.
  void holdClock(Object token) {
    if (_clockHolds.add(token)) _syncClock();
  }

  /// Releases a hold placed by [holdClock].
  void releaseClock(Object token) {
    if (_clockHolds.remove(token)) _syncClock();
  }

  /// Runs [action] (typically showing a modal sheet) with the clock held.
  Future<T> whileClockHeld<T>(Future<T> Function() action) async {
    final token = Object();
    holdClock(token);
    try {
      return await action();
    } finally {
      releaseClock(token);
    }
  }

  /// Starts or stops the stopwatch and ticker to match [_clockShouldRun].
  void _syncClock() {
    if (_clockShouldRun) {
      if (!_stopwatch.isRunning) {
        _stopwatch.start();
        _scheduleTick();
      }
    } else {
      _stopwatch.stop();
      _ticker?.cancel();
      _ticker = null;
    }
    if (!_disposed) _clock.value = elapsedSeconds;
  }

  /// Fires at the next whole second of game time to update [clock].
  void _scheduleTick() {
    _ticker?.cancel();
    final intoSecond = elapsed.inMicroseconds % Duration.microsecondsPerSecond;
    _ticker = Timer(
      Duration(microseconds: Duration.microsecondsPerSecond - intoSecond),
      () {
        if (!_stopwatch.isRunning || _disposed) return;
        _clock.value = elapsedSeconds;
        _scheduleTick();
      },
    );
  }

  // -- Game lifecycle --

  /// Clears the per-game state shared by [newGame] and [resumePuzzle].
  void _resetSession({int elapsedSeconds = 0}) {
    _selectedRow = null;
    _selectedCol = null;
    _activeNumber = null;
    _isEraseMode = false;
    _isPencilMode = false;
    _isColorMode = false;
    _activeColor = null;
    _isPaused = false;
    _isSolvedNotified = false;
    _stopwatch
      ..stop()
      ..reset();
    _elapsedOffset = elapsedSeconds;
    _clearHint();
    _hintLoading = false;
    _hintGen = HintGenerator();
    _hintCounts.clear();
    _hintStrategyCounts.clear();
    _mistakeCount = 0;
    _playerFilledCount = 0;
    _wrongCellsAtAnalysis = [];
    _analysisCache = null;
    _error = null;
    _boardChanged();
  }

  Future<void> newGame(Difficulty difficulty) async {
    final token = ++_loadToken;
    _puzzle = null;
    _resetSession();
    _syncClock();
    notifyListeners();

    // The screen may have been closed, or another game started, while the
    // generator ran; then this result belongs to nobody.
    bool stale() => _disposed || token != _loadToken;

    try {
      var puzzle = await _puzzleSource(difficulty);
      if (stale()) return;
      puzzle ??= await _puzzleSource(difficulty);
      if (stale()) return;
      if (puzzle == null) {
        _error = 'Failed to generate puzzle. Please try again.';
        notifyListeners();
        return;
      }
      _puzzle = puzzle;
    } catch (e) {
      if (stale()) return;
      _error = 'Puzzle generation error: $e';
      notifyListeners();
      return;
    }

    _boardChanged();
    _syncClock();
    notifyListeners();
  }

  static Future<Puzzle?> _generateInBackground(Difficulty difficulty) =>
      compute(_generatePuzzle, difficulty);

  static Puzzle? _generatePuzzle(Difficulty difficulty) {
    return PuzzleGenerator(random: Random()).generate(difficulty);
  }

  /// Resume from a saved puzzle (no generation needed).
  void resumePuzzle(
    Puzzle puzzle, {
    int elapsedSeconds = 0,
    Map<HintLevel, int> hintsByLevel = const {},
    Map<StrategyType, int> hintsByStrategy = const {},
    int mistakeCount = 0,
  }) {
    _loadToken++;
    _puzzle = puzzle;
    _resetSession(elapsedSeconds: elapsedSeconds);
    _hintCounts.addAll(hintsByLevel);
    _hintStrategyCounts.addAll(hintsByStrategy);
    _mistakeCount = mistakeCount;
    _syncClock();
    notifyListeners();
  }

  void togglePause() {
    if (_puzzle == null || _puzzle!.isSolved) return;
    _isPaused = !_isPaused;
    _syncClock();
    notifyListeners();
  }

  void deselect() {
    if (_selectedRow == null &&
        _selectedCol == null &&
        _activeNumber == null &&
        _activeColor == null &&
        !_isEraseMode) {
      return;
    }
    _selectedRow = null;
    _selectedCol = null;
    _activeNumber = null;
    _activeColor = null;
    _isEraseMode = false;
    notifyListeners();
  }

  void selectCell(int row, int col) {
    if (_isPaused || _puzzle == null) return;

    // Color-first mode: paint (or with 0, clear) the tapped cell.
    if (_isColorMode &&
        _activeColor != null &&
        _selectedRow == null &&
        _selectedCol == null &&
        !_puzzle!.isSolved) {
      _paint(row, col, _activeColor!);
      notifyListeners();
      return;
    }

    // Erase-first mode: erase user-filled cells or clear candidates on tap.
    if (_isEraseMode && _selectedRow == null && _selectedCol == null) {
      final cell = _puzzle!.board.getCell(row, col);
      if (!cell.isGiven && cell.isFilled) {
        _clearCellAt(row, col);
      } else if (cell.isEmpty && cell.candidates.isNotEmpty) {
        final prevCandidates = cell.candidates.copy();
        cell.candidates.clear();
        _boardChanged();
        _puzzle!.history.push(
          Move(
            row: row,
            col: col,
            type: MoveType.removeCandidate,
            previousCandidates: prevCandidates,
            newCandidates: CandidateSet(),
          ),
        );
        _clearHint();
        notifyListeners();
      }
      return;
    }

    // Number-first mode: fill empty cells with the active number.
    if (_activeNumber != null && _selectedRow == null && _selectedCol == null) {
      final cell = _puzzle!.board.getCell(row, col);
      if (!cell.isGiven && cell.isEmpty) {
        if (_isPencilMode) {
          final prevCandidates = cell.candidates.copy();
          cell.toggleCandidate(_activeNumber!);
          _boardChanged();
          final newCandidates = cell.candidates.copy();
          _puzzle!.history.push(
            Move(
              row: row,
              col: col,
              type: cell.candidates.contains(_activeNumber!)
                  ? MoveType.addCandidate
                  : MoveType.removeCandidate,
              previousCandidates: prevCandidates,
              newCandidates: newCandidates,
            ),
          );
          _clearHint();
        } else {
          _placeValue(row, col, _activeNumber!);
          if (remainingCount(_activeNumber!) == 0) _activeNumber = null;
        }
        notifyListeners();
        return;
      }
    }

    // Normal cell-first selection.
    _activeNumber = null;
    _activeColor = null;
    _isEraseMode = false;
    if (_selectedRow == row && _selectedCol == col) {
      _selectedRow = null;
      _selectedCol = null;
    } else {
      _selectedRow = row;
      _selectedCol = col;
    }
    notifyListeners();
  }

  void moveSelection(int dRow, int dCol) {
    if (_puzzle == null || _isPaused) return;
    final r = ((_selectedRow ?? 4) + dRow).clamp(0, 8);
    final c = ((_selectedCol ?? 4) + dCol).clamp(0, 8);
    _selectedRow = r;
    _selectedCol = c;
    _isEraseMode = false;
    notifyListeners();
  }

  void togglePencilMode() {
    if (!notesEnabled) return;
    _isPencilMode = !_isPencilMode;
    _isEraseMode = false;
    if (_isPencilMode) _leaveColorMode();
    notifyListeners();
  }

  // -- Color marks --

  /// Switches the number pad between digits and color swatches.
  void toggleColorMode() {
    if (_puzzle == null || _isPaused || _puzzle!.isSolved) return;
    if (_isColorMode) {
      _leaveColorMode();
    } else {
      _isColorMode = true;
      _isPencilMode = false;
      _isEraseMode = false;
      _activeNumber = null;
    }
    notifyListeners();
  }

  void _leaveColorMode() {
    _isColorMode = false;
    _activeColor = null;
  }

  /// Picks color [color] (1 to [Puzzle.colorCount]), or 0 to remove
  /// colors. With a cell selected this paints it, or clears it if it already
  /// has that color; with none selected it arms (or disarms) the color for
  /// tapping cells, like a digit in number-first mode.
  void chooseColor(int color) {
    if (_puzzle == null || _isPaused || !_isColorMode) return;
    if (_puzzle!.isSolved) return;
    if (color < 0 || color > Puzzle.colorCount) return;
    if (_selectedRow != null && _selectedCol != null) {
      _paint(_selectedRow!, _selectedCol!, color);
    } else {
      _activeColor = _activeColor == color ? null : color;
    }
    notifyListeners();
  }

  /// Sets the color of (row, col) to [color], or clears it when it already
  /// has that color. 0 clears.
  void _paint(int row, int col, int color) {
    final previous = _puzzle!.colorAt(row, col);
    final next = previous == color ? 0 : color;
    if (next == previous) return;
    _puzzle!.cellColors[row * 9 + col] = next;
    _puzzle!.history.push(
      Move(
        row: row,
        col: col,
        type: MoveType.setColor,
        previousColor: previous,
        newColor: next,
      ),
    );
  }

  /// Removes every color mark, as one undo step.
  void clearAllColors() {
    if (_puzzle == null || _isPaused || _puzzle!.isSolved) return;
    final colors = _puzzle!.cellColors;
    final moves = <Move>[
      for (var i = 0; i < 81; i++)
        if (colors[i] != 0)
          Move(
            row: i ~/ 9,
            col: i % 9,
            type: MoveType.setColor,
            previousColor: colors[i],
          ),
    ];
    if (moves.isEmpty) return;
    colors.fillRange(0, 81, 0);
    _puzzle!.history.pushAll(moves);
    _activeColor = null;
    notifyListeners();
  }

  void enterValue(int value) {
    if (_puzzle == null) return;
    if (_isColorMode) {
      chooseColor(value);
      return;
    }
    if (_isPaused || _puzzle!.isSolved) return;

    // No cell selected → activate/toggle number-first mode.
    if (_selectedRow == null || _selectedCol == null) {
      _isEraseMode = false;
      _activeNumber = (_activeNumber == value) ? null : value;
      notifyListeners();
      return;
    }

    // Cell selected → cell-first input.
    _activeNumber = null;
    _isEraseMode = false;
    final cell = _puzzle!.board.getCell(_selectedRow!, _selectedCol!);
    if (cell.isGiven) return;

    if (_isPencilMode) {
      if (cell.isFilled) return;
      final prevCandidates = cell.candidates.copy();
      cell.toggleCandidate(value);
      _boardChanged();
      final newCandidates = cell.candidates.copy();

      _puzzle!.history.push(
        Move(
          row: _selectedRow!,
          col: _selectedCol!,
          type: cell.candidates.contains(value)
              ? MoveType.addCandidate
              : MoveType.removeCandidate,
          previousCandidates: prevCandidates,
          newCandidates: newCandidates,
        ),
      );
      _clearHint();
    } else {
      // If same value, treat as clear.
      if (cell.value == value) {
        clearCell();
        return;
      }

      _placeValue(_selectedRow!, _selectedCol!, value);
    }
    notifyListeners();
  }

  /// Place a value at (row, col) with undo history. Used by both
  /// cell-first and number-first input modes.
  void _placeValue(int row, int col, int value) {
    _clearHint();
    final cell = _puzzle!.board.getCell(row, col);
    final prevValue = cell.value;
    final prevCandidates = cell.candidates.copy();
    cell.setValue(value);
    _boardChanged();

    // Auto-remove the placed digit from peer candidates.
    var removedPeers = assistToggles.autoRemoveCandidates
        ? _puzzle!.board.removeCandidateFromPeers(row, col, value)
        : <(int, int, int)>[];

    // When all 9 instances of a digit are placed, remove any remaining
    // candidates for that digit board-wide. This is not an assist — it's a
    // logical necessity because the numpad disables completed digits,
    // leaving no way to manually remove stale candidates.
    if (remainingCount(value) == 0) {
      removedPeers = [
        ...removedPeers,
        ..._puzzle!.board.removeCandidateEverywhere(value),
      ];
    }

    _puzzle!.history.push(
      Move(
        row: row,
        col: col,
        type: MoveType.setValue,
        previousValue: prevValue,
        newValue: value,
        previousCandidates: prevCandidates,
        newCandidates: CandidateSet(),
        removedPeerCandidates: removedPeers,
      ),
    );

    // Count mistakes: check if the placed value conflicts with any peer.
    if (conflicts.contains((row, col))) {
      _mistakeCount++;
    }

    if (_puzzle!.isSolved) _syncClock();
  }

  void clearCell() {
    if (_puzzle == null) return;
    if (_isColorMode) {
      chooseColor(0);
      return;
    }
    if (_selectedRow == null || _selectedCol == null) {
      // No cell selected → toggle erase mode (like number-first mode).
      _activeNumber = null;
      _isEraseMode = !_isEraseMode;
      notifyListeners();
      return;
    }
    _clearCellAt(_selectedRow!, _selectedCol!);
  }

  /// Selects the cell at [row], [col] and clears its value.
  void clearCellAt(int row, int col) {
    if (_puzzle == null || _isPaused) return;
    _selectedRow = row;
    _selectedCol = col;
    _activeNumber = null;
    _isEraseMode = false;
    _clearCellAt(row, col);
  }

  void _clearCellAt(int row, int col) {
    // A finished puzzle stays finished.
    if (_isPaused || _puzzle!.isSolved) return;

    final cell = _puzzle!.board.getCell(row, col);
    if (cell.isGiven || cell.isEmpty) return;

    _puzzle!.history.push(
      Move(
        row: row,
        col: col,
        type: MoveType.clearValue,
        previousValue: cell.value,
        newValue: 0,
        previousCandidates: cell.candidates.copy(),
      ),
    );
    cell.clearValue();
    _boardChanged();
    _clearHint();
    notifyListeners();
  }

  void _applyUndo(Move move) {
    if (move.type == MoveType.setColor) {
      _puzzle!.cellColors[move.row * 9 + move.col] = move.previousColor;
      return;
    }
    final cell = _puzzle!.board.getCell(move.row, move.col);
    if (move.previousValue != 0) {
      cell.setValue(move.previousValue);
    } else {
      cell.clearValue();
    }
    cell.setCandidates(move.previousCandidates);

    // Restore candidates that were auto-removed from peers.
    for (final (r, c, v) in move.removedPeerCandidates) {
      _puzzle!.board.getCell(r, c).addCandidate(v);
    }
  }

  void _applyRedo(Move move) {
    if (move.type == MoveType.setColor) {
      _puzzle!.cellColors[move.row * 9 + move.col] = move.newColor;
      return;
    }
    final cell = _puzzle!.board.getCell(move.row, move.col);
    if (move.newValue != 0) {
      cell.setValue(move.newValue);
    } else {
      cell.clearValue();
    }
    cell.setCandidates(move.newCandidates);

    // Re-apply auto-removed peer candidates.
    for (final (r, c, v) in move.removedPeerCandidates) {
      _puzzle!.board.getCell(r, c).removeCandidate(v);
    }
  }

  void undo() {
    // A finished puzzle stays finished: undoing would reopen a game whose
    // stats are already recorded.
    if (_puzzle == null || _isPaused || _puzzle!.isSolved) return;
    final moves = _puzzle!.history.undo();
    if (moves == null) return;

    for (final move in moves.reversed) {
      _applyUndo(move);
    }
    _boardChanged();

    _clearHint();

    _selectedRow = moves.first.row;
    _selectedCol = moves.first.col;
    _isEraseMode = false;
    notifyListeners();
  }

  void redo() {
    if (_puzzle == null || _isPaused || _puzzle!.isSolved) return;
    final moves = _puzzle!.history.redo();
    if (moves == null) return;

    for (final move in moves) {
      _applyRedo(move);
    }
    _boardChanged();

    _clearHint();

    _selectedRow = moves.last.row;
    _selectedCol = moves.last.col;
    _isEraseMode = false;

    if (_puzzle!.isSolved) _syncClock();
    notifyListeners();
  }

  // -- Auto-fill notes --

  /// Fill all valid candidates in every empty cell as a single undo step.
  void autoFillAllNotes() {
    if (_puzzle == null || _isPaused || _puzzle!.isSolved) return;

    final board = _puzzle!.board;
    final moves = <Move>[];

    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled) continue;

        // Compute valid candidates via peer bitmask.
        var usedBits = 0;
        for (final peer in board.peers(r, c)) {
          if (peer.isFilled) usedBits |= 1 << peer.value;
        }
        final candidateBits = 0x3FE & ~usedBits;
        final newCandidates = CandidateSet(candidateBits);
        final prevCandidates = cell.candidates.copy();

        if (newCandidates == prevCandidates) continue;

        moves.add(
          Move(
            row: r,
            col: c,
            type: MoveType.setCandidates,
            previousCandidates: prevCandidates,
            newCandidates: newCandidates,
          ),
        );

        cell.setCandidates(newCandidates);
      }
    }

    if (moves.isEmpty) return;

    _boardChanged();
    _puzzle!.history.pushAll(moves);
    _clearHint();
    notifyListeners();
  }

  // -- Analysis --

  /// Number of cells the player filled before analysis was triggered.
  /// Captured at the moment [analyzePuzzle] is called (before the solution
  /// fills the remaining cells).
  int _playerFilledCount = 0;
  int get playerFilledCount => _playerFilledCount;

  /// Wrong values cleared during analysis (for prepending removal steps).
  List<Removal> _wrongCellsAtAnalysis = [];
  List<Removal> get wrongCellsAtAnalysis => _wrongCellsAtAnalysis;

  /// Fill all remaining cells with the solution and mark as analyzed.
  ///
  /// After calling this, the puzzle is complete and no longer interactive.
  /// If the player placed wrong values, those cells are cleared first so
  /// the analysis step-by-step can show the corrections.
  void analyzePuzzle() {
    if (_puzzle == null) return;

    // Snapshot the player's progress before filling.
    _playerFilledCount = 0;
    _wrongCellsAtAnalysis = [];
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final initial = _puzzle!.initialBoard.getCell(r, c);
        final current = _puzzle!.board.getCell(r, c);
        if (!initial.isGiven && current.isFilled) {
          _playerFilledCount++;
          // Detect wrong values.
          if (current.value != _puzzle!.solution.getCell(r, c).value) {
            _wrongCellsAtAnalysis.add(Removal(r, c, current.value));
          }
        }
      }
    }

    // Clear wrong values before filling with solution.
    for (final wrong in _wrongCellsAtAnalysis) {
      _puzzle!.board.getCell(wrong.row, wrong.col).clearValue();
    }

    // Fill all empty cells with solution values.
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = _puzzle!.board.getCell(r, c);
        if (cell.isEmpty) {
          cell.setValue(_puzzle!.solution.getCell(r, c).value);
        }
      }
    }

    _boardChanged();
    _puzzle!.completionType = CompletionType.analyzed;
    _syncClock();
    _isSolvedNotified = true; // Prevent solved celebration from firing.
    _clearHint();
    notifyListeners();
  }

  PuzzleAnalysis? _analysisCache;

  /// Builds the full [PuzzleAnalysis] for the current puzzle off the UI
  /// isolate, including the wrong-value correction step recorded by
  /// [analyzePuzzle].
  ///
  /// Generated puzzles carry their solve path, but resumed and scanned ones
  /// do not (it is not persisted), so the solve is recomputed when missing.
  Future<PuzzleAnalysis> computeAnalysis() async {
    final puzzle = _puzzle;
    if (puzzle == null) throw StateError('No puzzle loaded');
    final cached = _analysisCache;
    if (cached != null) return cached;
    final analysis = await compute(_analyze, (
      initialBoard: puzzle.initialBoard.clone(),
      solution: puzzle.solution.clone(),
      difficulty: puzzle.difficulty,
      solveResult: puzzle.solveResult,
      wrongCells: List.of(_wrongCellsAtAnalysis),
    ));
    if (identical(puzzle, _puzzle)) _analysisCache = analysis;
    return analysis;
  }

  static PuzzleAnalysis _analyze(
    ({
      Board initialBoard,
      Board solution,
      Difficulty difficulty,
      SolveResult? solveResult,
      List<Removal> wrongCells,
    })
    args,
  ) {
    final solveResult = args.solveResult ?? Solver().solve(args.initialBoard);
    if (solveResult.steps.isEmpty) {
      throw StateError('This puzzle cannot be solved logically.');
    }
    return PuzzleAnalyzer.analyze(
      Puzzle(
        initialBoard: args.initialBoard,
        solution: args.solution,
        board: args.initialBoard,
        difficulty: args.difficulty,
        solveResult: solveResult,
      ),
      wrongCells: args.wrongCells,
    );
  }

  // -- Hints --

  /// Shows the next hint layer, generating a fresh hint first when none is
  /// showing or every allowed layer has been shown.
  ///
  /// Hint generation runs the solver, so it happens off the UI isolate.
  Future<void> requestHint() async {
    if (_puzzle == null || _isPaused || _puzzle!.isSolved) return;
    if (maxHintLayer <= 0) return; // hints disabled

    // If we've shown all allowed layers, generate a new hint on next press.
    if (_currentHint == null || _hintLayer >= maxHintLayer) {
      if (_hintLoading) return;
      final puzzle = _puzzle!;
      _hintLoading = true;
      notifyListeners();

      HintResult? result;
      try {
        // The player can keep editing while the solver runs; a hint for a
        // board that has since changed may be wrong, so solve again.
        for (var attempt = 0; attempt < 3; attempt++) {
          final version = _boardVersion;
          final (hint, generator) = await compute(_generateHint, (
            generator: _hintGen,
            board: puzzle.board.clone(),
            solution: puzzle.solution,
            initialBoard: puzzle.initialBoard,
          ));
          if (_disposed || !identical(puzzle, _puzzle)) return;
          _hintGen = generator;
          if (version == _boardVersion) {
            result = hint;
            break;
          }
        }
      } finally {
        if (!_disposed && identical(puzzle, _puzzle)) {
          _hintLoading = false;
          notifyListeners();
        }
      }
      if (_isPaused || puzzle.isSolved) return;

      switch (result) {
        case HintFound(:final hint):
          _currentHint = hint;
          _hintLayer = 0;
        case HintNotAvailable() || null:
          return;
        case HintNeedsCandidates(:final placementHint):
          _showCandidatePrompt = true;
          _pendingPlacementHint = placementHint;
          notifyListeners();
          return;
      }
    }

    _showLayer(_hintLayer + 1);
    notifyListeners();
  }

  /// Marks hint layer [layer] of [_currentHint] as shown and counts it.
  void _showLayer(int layer) {
    _hintLayer = layer;
    _hintShownAtSecond = _cooldownStartSecond;
    final level = HintLevel.values[_hintLayer - 1];
    _hintCounts[level] = (_hintCounts[level] ?? 0) + 1;
    final strategy = _currentHint!.step.strategy;
    _hintStrategyCounts[strategy] = (_hintStrategyCounts[strategy] ?? 0) + 1;
  }

  /// The game-clock second a cooldown starting now counts from: rounded up,
  /// so a cooldown always lasts at least its full length and ends exactly on
  /// a [clock] tick.
  int get _cooldownStartSecond {
    final micros = elapsed.inMicroseconds;
    return (micros + Duration.microsecondsPerSecond - 1) ~/
        Duration.microsecondsPerSecond;
  }

  /// Runs [HintGenerator.generateHint] in a background isolate. The generator
  /// is sent back so its solve cache survives for the next request.
  static (HintResult, HintGenerator) _generateHint(
    ({HintGenerator generator, Board board, Board solution, Board initialBoard})
    args,
  ) {
    final result = args.generator.generateHint(
      args.board,
      solution: args.solution,
      initialBoard: args.initialBoard,
    );
    return (result, args.generator);
  }

  /// User chose to auto-fill candidates and get a proper hint.
  Future<void> acceptCandidatePrompt() {
    _showCandidatePrompt = false;
    _pendingPlacementHint = null;
    autoFillAllNotes();
    return requestHint();
  }

  /// User declined to fill candidates — show the placement-only hint.
  void declineCandidatePrompt() {
    _showCandidatePrompt = false;
    if (_pendingPlacementHint != null) {
      _currentHint = _pendingPlacementHint;
      _pendingPlacementHint = null;
      _showLayer(1);
    } else {
      _pendingPlacementHint = null;
    }
    notifyListeners();
  }

  /// User dismissed the candidate prompt without choosing.
  void dismissCandidatePrompt() {
    _showCandidatePrompt = false;
    _pendingPlacementHint = null;
    notifyListeners();
  }

  void dismissHint() {
    if (_currentHint == null && !_showCandidatePrompt) return;
    _clearHint();
    notifyListeners();
  }

  void _clearHint() {
    _currentHint = null;
    _hintLayer = 0;
    _hintShownAtSecond = null;
    _showCandidatePrompt = false;
    _pendingPlacementHint = null;
  }

  /// Cells involved in the current hint pattern (for board highlighting).
  Set<(int, int)> get hintInvolvedCells {
    if (_currentHint == null || _hintLayer < 2) return {};
    return _currentHint!.step.involvedCells.map((c) => (c.row, c.col)).toSet();
  }

  /// Cells where a value should be placed (answer-level highlight).
  Set<(int, int)> get hintPlacementCells {
    if (_currentHint == null || _hintLayer < 3) return {};
    return _currentHint!.step.placements.map((p) => (p.row, p.col)).toSet();
  }

  // -- Computed state --

  /// Invalidates everything derived from the board's values or candidates.
  /// Call after every change to the board.
  void _boardChanged() {
    _boardVersion++;
    _conflictsCache = null;
    _digitCountsCache = null;
  }

  /// Cells whose value clashes with a peer. Computed once per board change.
  Set<(int, int)> get conflicts {
    if (_puzzle == null) return const {};
    return _conflictsCache ??= Set.unmodifiable(_computeConflicts());
  }

  Set<(int, int)> _computeConflicts() {
    final result = <(int, int)>{};
    final board = _puzzle!.board;

    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isEmpty) continue;

        for (final peer in board.getRow(r)) {
          if (peer.col != c && peer.value == cell.value) {
            result.add((r, c));
            result.add((r, peer.col));
          }
        }
        for (final peer in board.getColumn(c)) {
          if (peer.row != r && peer.value == cell.value) {
            result.add((r, c));
            result.add((peer.row, c));
          }
        }
        for (final peer in board.getBox(cell.box)) {
          if ((peer.row != r || peer.col != c) && peer.value == cell.value) {
            result.add((r, c));
            result.add((peer.row, peer.col));
          }
        }
      }
    }
    return result;
  }

  bool isSelected(int row, int col) =>
      _selectedRow == row && _selectedCol == col;

  bool isRelatedToSelected(int row, int col) {
    if (!assistToggles.highlightRelated) return false;
    if (_selectedRow == null || _selectedCol == null) return false;
    if (row == _selectedRow && col == _selectedCol) return false;
    if (row == _selectedRow || col == _selectedCol) return true;
    final selBox = (_selectedRow! ~/ 3) * 3 + _selectedCol! ~/ 3;
    final cellBox = (row ~/ 3) * 3 + col ~/ 3;
    return cellBox == selBox;
  }

  bool hasSameValueAsSelected(int row, int col) {
    if (!assistToggles.highlightSameDigit) return false;
    if (_puzzle == null) return false;
    final cell = _puzzle!.board.getCell(row, col);
    final cellValue = cell.value;

    // Highlight cells matching the active number.
    if (_activeNumber != null) {
      return cellValue == _activeNumber ||
          (cellValue == 0 && cell.candidates.contains(_activeNumber!));
    }

    // Highlight cells matching the selected cell's value.
    if (_selectedRow == null || _selectedCol == null) return false;
    if (row == _selectedRow && col == _selectedCol) return false;
    final selValue = _puzzle!.board.getCell(_selectedRow!, _selectedCol!).value;
    if (selValue == 0) return false;
    return cellValue == selValue ||
        (cellValue == 0 && cell.candidates.contains(selValue));
  }

  /// How many more times [value] can be placed (9 minus its count).
  int remainingCount(int value) {
    if (_puzzle == null) return 9;
    final counts = _digitCountsCache ??= _countDigits();
    return 9 - counts[value];
  }

  List<int> _countDigits() {
    final counts = List.filled(10, 0);
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        counts[_puzzle!.board.getCell(r, c).value]++;
      }
    }
    return counts;
  }

  String get formattedTime => formatGameTime(elapsedSeconds);

  /// Formats [seconds] of game time as mm:ss.
  static String formatGameTime(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  /// Build a [GameStats] snapshot from the current session.
  GameStats toGameStats({
    required bool showTimer,
    required String boardLayout,
  }) => GameStats(
    id: DateTime.now().millisecondsSinceEpoch.toString(),
    difficulty: _puzzle!.difficulty,
    solveTimeSeconds: _elapsedSeconds,
    completed:
        _puzzle!.isSolved && _puzzle!.completionType != CompletionType.analyzed,
    hintsByLevel: Map.of(_hintCounts),
    hintsByStrategy: Map.of(_hintStrategyCounts),
    playedAt: DateTime.now(),
    puzzleId: _puzzle!.initialBoard.toFlatString(),
    assistLevel: assistToggles.statsLabel,
    assistToggles: assistToggles.toJson(),
    notesEnabled: notesEnabled,
    showTimer: showTimer,
    boardLayout: boardLayout,
    mistakeCount: _mistakeCount,
    // Only an analysis sets a type on the puzzle; any other finished game
    // was solved by the player or, if unsolved, abandoned.
    completionType:
        _puzzle!.completionType ??
        (_puzzle!.isSolved ? CompletionType.solved : CompletionType.abandoned),
  );

  @override
  void dispose() {
    _disposed = true;
    _stopwatch.stop();
    _ticker?.cancel();
    _clock.dispose();
    super.dispose();
  }
}
