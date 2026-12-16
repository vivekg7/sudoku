import 'dart:async';

import 'package:sudoku_core/sudoku_core.dart';

import 'game_timer.dart';
import 'hint_ladder.dart';
import 'input_handler.dart';
import 'terminal.dart';
import 'tui_renderer.dart';

/// Interactive TUI Sudoku game with raw keyboard input and real-time updates.
///
/// Borrows the session's [Terminal] and [InputHandler]; the caller enters
/// and leaves raw mode.
class TuiGame {
  final Puzzle puzzle;
  final Terminal _terminal;
  final InputHandler _input;
  final TuiRenderer _renderer = TuiRenderer();
  final GameTimer _timer = GameTimer();
  final HintLadder _hints;

  int _cursorRow = 0;
  int _cursorCol = 0;
  bool _noteMode = false;
  bool _showCandidates = false;
  bool _paused = false;

  int _mistakeCount;

  // Analysis result, shown after the game ends.
  PuzzleAnalysis? _analysis;

  // Status messages
  String? _statusMessage;
  Set<(int, int)> _conflictCells = {};
  Set<(int, int)> _hintCells = {};

  // Confirmation state
  _ConfirmAction? _pendingConfirm;

  // Game completion
  final Completer<void> _gameComplete = Completer<void>();

  /// Creates a game. [initialElapsedSeconds], [hintsByLevel],
  /// [hintsByStrategy] and [mistakeCount] restore a saved game's progress.
  TuiGame(
    this.puzzle, {
    required this._terminal,
    required this._input,
    int initialElapsedSeconds = 0,
    Map<HintLevel, int> hintsByLevel = const {},
    Map<StrategyType, int> hintsByStrategy = const {},
    this._mistakeCount = 0,
  }) : _hints = HintLadder(
         counts: hintsByLevel,
         strategyCounts: hintsByStrategy,
       ) {
    if (initialElapsedSeconds > 0) {
      _timer.setInitialOffset(initialElapsedSeconds);
    }
  }

  /// Current elapsed seconds (for saving).
  int get elapsedSeconds => _timer.elapsedSeconds;

  /// Hints taken so far, by layer (for saving).
  Map<HintLevel, int> get hintsByLevel => _hints.counts;

  /// Hints taken so far, by strategy (for saving).
  Map<StrategyType, int> get hintsByStrategy => _hints.strategyCounts;

  /// Conflicting placements so far (for saving).
  int get mistakeCount => _mistakeCount;

  /// Runs the game until the player quits or finishes.
  Future<void> run() async {
    _terminal.clear();
    _timer.start();
    _redraw();

    // Redraw every second for the clock and the hint cooldown countdown.
    final tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!puzzle.isSolved) _redraw();
    });
    final keys = _input.keys.listen(_onKey);
    final resizes = _terminal.resizes.listen((_) => _redraw());
    try {
      await _gameComplete.future;
    } finally {
      tick.cancel();
      _timer.pause();
      await keys.cancel();
      await resizes.cancel();
    }
  }

  /// Ends [run]. Several keys can arrive before the key subscription is
  /// cancelled, so this must tolerate being called again.
  void _finish() {
    if (!_gameComplete.isCompleted) _gameComplete.complete();
  }

  void _onKey(KeyEvent event) {
    // Handle confirmation prompts first
    if (_pendingConfirm != null) {
      _handleConfirmation(event);
      return;
    }

    // When solved, any key exits
    if (puzzle.isSolved) {
      _finish();
      return;
    }

    // Ctrl-C asks before quitting, like q; a second Ctrl-C confirms.
    if (event is InterruptKey) {
      _pendingConfirm = _ConfirmAction.quit;
      _redraw();
      return;
    }

    // When paused, only handle unpause
    if (_paused) {
      if (event is CharKey && (event.char == 'p' || event.char == ' ')) {
        _togglePause();
      }
      return;
    }

    switch (event) {
      case ArrowKey(:final direction):
        _moveCursor(direction);
      case CharKey(:final char):
        _handleChar(char);
      case BackspaceKey():
        _clearCell();
      case EscapeKey():
        if (_noteMode) {
          _noteMode = false;
          _statusMessage = null;
          _redraw();
        }
      case EnterKey() || InterruptKey() || UnknownKey():
        break;
    }
  }

  void _handleChar(String char) {
    // Digit input
    if (char.codeUnitAt(0) >= 0x31 && char.codeUnitAt(0) <= 0x39) {
      final value = int.parse(char);
      if (_noteMode) {
        _toggleCandidate(value);
      } else {
        _setValue(value);
      }
      return;
    }

    // Clear with 0
    if (char == '0') {
      _clearCell();
      return;
    }

    switch (char.toLowerCase()) {
      case 'w':
        _moveCursor(Direction.up);
      case 'a':
        _moveCursor(Direction.left);
      case 's':
        _moveCursor(Direction.down);
      case 'd':
        _moveCursor(Direction.right);
      case 'n':
        _noteMode = !_noteMode;
        _statusMessage = _noteMode
            ? 'Note mode ON - digits toggle candidates'
            : null;
        _redraw();
      case 'c':
        _showCandidates = !_showCandidates;
        _statusMessage = _showCandidates
            ? 'Showing candidates'
            : 'Hiding candidates';
        _redraw();
      case 'h':
        _handleHint();
      case 'u':
        _handleUndo();
      case 'r':
        _handleRedo();
      case 'p' || ' ':
        _togglePause();
      case 'f':
        _handleFill();
      case 'q':
        _pendingConfirm = _ConfirmAction.quit;
        _redraw();
      case 'x':
        _pendingConfirm = _ConfirmAction.solve;
        _redraw();
      case '!':
        _pendingConfirm = _ConfirmAction.analyze;
        _redraw();
    }
  }

  void _handleConfirmation(KeyEvent event) {
    final action = _pendingConfirm!;
    _pendingConfirm = null;

    final confirmed = switch (event) {
      CharKey(:final char) => char.toLowerCase() == 'y',
      InterruptKey() => action == _ConfirmAction.quit,
      _ => false,
    };

    if (!confirmed) {
      _statusMessage = 'Cancelled.';
      _redraw();
      return;
    }

    switch (action) {
      case _ConfirmAction.quit:
        _finish();
      case _ConfirmAction.solve:
        _solvePuzzle();
      case _ConfirmAction.analyze:
        _analyzePuzzle();
      case _ConfirmAction.revealAnswer:
        _hints.revealAnswer();
        _showHint();
    }
  }

  void _moveCursor(Direction dir) {
    switch (dir) {
      case Direction.up:
        _cursorRow = (_cursorRow - 1 + 9) % 9;
      case Direction.down:
        _cursorRow = (_cursorRow + 1) % 9;
      case Direction.left:
        _cursorCol = (_cursorCol - 1 + 9) % 9;
      case Direction.right:
        _cursorCol = (_cursorCol + 1) % 9;
    }
    _conflictCells = {};
    _statusMessage = null;
    _redraw();
  }

  void _setValue(int value) {
    final cell = puzzle.board.getCell(_cursorRow, _cursorCol);
    if (cell.isGiven) {
      _statusMessage = 'Cannot modify a given cell.';
      _redraw();
      return;
    }

    puzzle.history.push(
      Move(
        row: _cursorRow,
        col: _cursorCol,
        type: MoveType.setValue,
        previousValue: cell.value,
        newValue: value,
        previousCandidates: cell.candidates.copy(),
        newCandidates: CandidateSet(),
      ),
    );

    cell.setValue(value);
    _clearHint();

    // Check for conflicts
    _conflictCells = _findConflicts(_cursorRow, _cursorCol, value);
    if (_conflictCells.isNotEmpty) {
      _mistakeCount++;
      _statusMessage = 'Conflict detected!';
    } else {
      _statusMessage = null;
    }

    _redraw();

    if (puzzle.isSolved) {
      _timer.pause();
      _redraw();
    }
  }

  void _clearCell() {
    final cell = puzzle.board.getCell(_cursorRow, _cursorCol);
    if (cell.isGiven) {
      _statusMessage = 'Cannot modify a given cell.';
      _redraw();
      return;
    }
    if (cell.isEmpty) return;

    puzzle.history.push(
      Move(
        row: _cursorRow,
        col: _cursorCol,
        type: MoveType.clearValue,
        previousValue: cell.value,
        newValue: 0,
        previousCandidates: cell.candidates.copy(),
      ),
    );

    cell.clearValue();
    _clearHint();
    _conflictCells = {};
    _statusMessage = null;
    _redraw();
  }

  void _toggleCandidate(int value) {
    final cell = puzzle.board.getCell(_cursorRow, _cursorCol);
    if (cell.isGiven || cell.isFilled) {
      _statusMessage = 'Cannot add notes to a filled cell.';
      _redraw();
      return;
    }

    final prevCandidates = cell.candidates.copy();
    cell.toggleCandidate(value);
    final newCandidates = cell.candidates.copy();

    puzzle.history.push(
      Move(
        row: _cursorRow,
        col: _cursorCol,
        type: cell.candidates.contains(value)
            ? MoveType.addCandidate
            : MoveType.removeCandidate,
        previousCandidates: prevCandidates,
        newCandidates: newCandidates,
      ),
    );

    if (!_showCandidates) _showCandidates = true;
    _statusMessage = null;
    _redraw();
  }

  void _handleUndo() {
    final moves = puzzle.history.undo();
    if (moves == null) {
      _statusMessage = 'Nothing to undo.';
      _redraw();
      return;
    }

    for (final move in moves.reversed) {
      final cell = puzzle.board.getCell(move.row, move.col);
      if (move.previousValue != 0) {
        cell.setValue(move.previousValue);
      } else {
        cell.clearValue();
      }
      cell.setCandidates(move.previousCandidates);

      for (final (r, c, v) in move.removedPeerCandidates) {
        puzzle.board.getCell(r, c).addCandidate(v);
      }
    }

    _cursorRow = moves.first.row;
    _cursorCol = moves.first.col;
    _conflictCells = {};
    _statusMessage = 'Undone.';
    _redraw();
  }

  void _handleRedo() {
    final moves = puzzle.history.redo();
    if (moves == null) {
      _statusMessage = 'Nothing to redo.';
      _redraw();
      return;
    }

    for (final move in moves) {
      final cell = puzzle.board.getCell(move.row, move.col);
      if (move.newValue != 0) {
        cell.setValue(move.newValue);
      } else {
        cell.clearValue();
      }
      cell.setCandidates(move.newCandidates);

      for (final (r, c, v) in move.removedPeerCandidates) {
        puzzle.board.getCell(r, c).removeCandidate(v);
      }
    }

    _cursorRow = moves.last.row;
    _cursorCol = moves.last.col;
    _conflictCells = {};
    _statusMessage = 'Redone.';
    _redraw();
  }

  void _handleHint() {
    switch (_hints.request(puzzle, fillCandidates: _fillForHint)) {
      case HintStep.shown:
        _showHint();
      case HintStep.coolingDown:
        // The footer already counts down; nothing else to say.
        _redraw();
      case HintStep.needsConfirmation:
        _pendingConfirm = _ConfirmAction.revealAnswer;
        _redraw();
      case HintStep.unavailable:
        _statusMessage = 'No hint available.';
        _hintCells = {};
        _redraw();
    }
  }

  void _fillForHint() {
    if (_fillCandidates(show: false) > 0) {
      _statusMessage =
          'Filled in candidates so the hint can use them '
          '(u to undo).';
    }
  }

  void _showHint() {
    // Highlight the cells involved once the answer is revealed.
    _hintCells = _hints.layer >= 3
        ? {for (final c in _hints.hint!.step.involvedCells) (c.row, c.col)}
        : {};
    _redraw();
  }

  void _togglePause() {
    _paused = !_paused;
    if (_paused) {
      _timer.pause();
      _statusMessage = 'Game paused. Press p or Space to resume.';
    } else {
      _timer.start();
      _statusMessage = null;
    }
    _redraw();
  }

  void _solvePuzzle() {
    // A revealed solution is not a solve: keep it out of the solved stats.
    puzzle.completionType = CompletionType.analyzed;
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = puzzle.board.getCell(r, c);
        if (cell.isEmpty) {
          cell.setValue(puzzle.solution.getCell(r, c).value);
        }
      }
    }
    _timer.pause();
    _statusMessage = null;
    _redraw();
  }

  void _handleFill() {
    final filled = _fillCandidates();
    _statusMessage = filled == 0
        ? 'All candidates already filled.'
        : 'Filled candidates for $filled cells.';
    _redraw();
  }

  /// Fills every empty cell's candidates from its peers as one undoable
  /// move; returns how many cells changed. [show] switches the board to the
  /// candidate view.
  int _fillCandidates({bool show = true}) {
    final board = puzzle.board;
    final moves = <Move>[];

    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled) continue;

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

    if (moves.isNotEmpty) {
      puzzle.history.pushAll(moves);
      _clearHint();
      if (show) _showCandidates = true;
    }
    return moves.length;
  }

  void _analyzePuzzle() {
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = puzzle.board.getCell(r, c);
        if (cell.isEmpty) {
          cell.setValue(puzzle.solution.getCell(r, c).value);
        }
      }
    }

    puzzle.completionType = CompletionType.analyzed;
    _timer.pause();

    if (puzzle.solveResult != null) {
      _analysis = PuzzleAnalyzer.analyze(puzzle);
    }

    _statusMessage = null;
    _redraw();
    _finish();
  }

  /// Analysis result, available after analyze is called.
  PuzzleAnalysis? get analysis => _analysis;

  void _clearHint() {
    _hints.reset();
    _hintCells = {};
  }

  Set<(int, int)> _findConflicts(int row, int col, int value) {
    final conflicts = <(int, int)>{};
    final board = puzzle.board;

    for (final c in board.getRow(row)) {
      if (c.col != col && c.value == value) {
        conflicts.add((row, c.col));
      }
    }
    for (final c in board.getColumn(col)) {
      if (c.row != row && c.value == value) {
        conflicts.add((c.row, col));
      }
    }
    final box = board.getBox(board.getCell(row, col).box);
    for (final c in box) {
      if ((c.row != row || c.col != col) && c.value == value) {
        conflicts.add((c.row, c.col));
      }
    }
    return conflicts;
  }

  void _redraw() {
    final showHint = !puzzle.isSolved && _hints.text != null;
    final state = RenderState(
      board: puzzle.board,
      cursorRow: _cursorRow,
      cursorCol: _cursorCol,
      noteMode: _noteMode,
      showCandidates: _showCandidates,
      timerText: _timer.formatted,
      difficulty: puzzle.difficulty,
      emptyCells: puzzle.emptyCellCount,
      paused: _paused,
      solved: puzzle.isSolved,
      statusMessage: _statusMessage,
      confirmPrompt: _pendingConfirm != null ? _confirmPromptText() : null,
      conflictCells: _conflictCells,
      hintCells: _hintCells,
      quoteId: puzzle.quoteId,
      hintText: showHint
          ? 'Hint (${_hints.level!.name}): ${_hints.text}'
          : null,
      hintFooter: showHint ? _hints.footer() : null,
    );
    _terminal.write(
      _renderer.renderFrame(state, _terminal.width, _terminal.height),
    );
  }

  String _confirmPromptText() {
    return switch (_pendingConfirm!) {
      _ConfirmAction.quit => 'Quit game? (y/n)',
      _ConfirmAction.solve => 'Reveal solution? This ends the game. (y/n)',
      _ConfirmAction.analyze => 'Analyze puzzle? This ends the game. (y/n)',
      _ConfirmAction.revealAnswer => 'Reveal the answer? (y/n)',
    };
  }

  /// Builds a [GameStats] from the current session.
  GameStats toGameStats() => GameStats(
    id: DateTime.now().millisecondsSinceEpoch.toString(),
    difficulty: puzzle.difficulty,
    solveTimeSeconds: _timer.elapsedSeconds,
    completed:
        puzzle.isSolved && puzzle.completionType != CompletionType.analyzed,
    hintsByLevel: Map.of(_hints.counts),
    hintsByStrategy: Map.of(_hints.strategyCounts),
    playedAt: DateTime.now(),
    puzzleId: puzzle.initialBoard.toFlatString(),
    mistakeCount: _mistakeCount,
    completionType: puzzle.completionType,
    boardLayout: 'cli',
    assistLevel: 'none',
  );
}

enum _ConfirmAction { quit, solve, analyze, revealAnswer }
