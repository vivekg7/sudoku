import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../state/game_state.dart';
import 'board_widget.dart';
import 'number_pad.dart';

/// A [GameState] on a blank board, for typing in a puzzle from a book or a
/// newspaper.
///
/// It reuses the game's board and number pad, so entry works exactly like
/// play: cell-first or number-first, undo and redo, and duplicate digits
/// flagged as conflicts as they are typed. Notes, colors and hints are off,
/// and the clock is held for good.
GameState createPuzzleEntryState(SettingsService settings) {
  final blank = Board.empty();
  final state = GameState()
    ..maxHintLayer = 0
    ..notesEnabled = false
    ..assistToggles = settings.assistToggles.copyWith(
      showConflicts: true,
      showRemainingCount: true,
      autoRemoveCandidates: false,
    )
    ..resumePuzzle(
      Puzzle(
        initialBoard: blank,
        solution: Board.empty(),
        board: blank.clone(),
        difficulty: Difficulty.beginner,
      ),
    );
  state.holdClock(#entry);
  return state;
}

/// How many digits have been entered on an entry board.
int enteredDigitCount(GameState state) {
  final board = state.puzzle?.board;
  if (board == null) return 0;
  var count = 0;
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      if (board.getCell(r, c).isFilled) count++;
    }
  }
  return count;
}

/// The Grid mode of the Import screen: a blank board and number pad to type
/// a puzzle's givens into, and the buttons to clear it or check and play it.
class PuzzleEntryView extends StatefulWidget {
  final GameState state;
  final SettingsService settings;

  /// Checks the entered puzzle and, if it is sound, offers to play it.
  final VoidCallback? onCheck;

  /// Empties the board (the caller confirms first).
  final VoidCallback onClear;

  const PuzzleEntryView({
    super.key,
    required this.state,
    required this.settings,
    required this.onCheck,
    required this.onClear,
  });

  @override
  State<PuzzleEntryView> createState() => _PuzzleEntryViewState();
}

class _PuzzleEntryViewState extends State<PuzzleEntryView> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'PuzzleEntry');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      includeSemantics: false,
      onKeyEvent: _onKeyEvent,
      child: ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) => SafeArea(
          top: false,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.state.deselect,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final sideBySide =
                    constraints.maxWidth >= 600 &&
                    constraints.maxWidth > constraints.maxHeight * 1.2;
                if (sideBySide) {
                  return Row(
                    children: [
                      Expanded(child: Center(child: _board(12))),
                      SizedBox(
                        width: (constraints.maxWidth * 0.4).clamp(300.0, 520.0),
                        child: SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: _controls(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: _board(8),
                        ),
                      ),
                    ),
                    ..._controls(context),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _board(double padding) => Padding(
    padding: EdgeInsets.all(padding),
    child: BoardWidget(
      gameState: widget.state,
      boardLayout: widget.settings.boardLayout,
    ),
  );

  List<Widget> _controls(BuildContext context) {
    final count = enteredDigitCount(widget.state);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          count == 0
              ? 'Type in the given digits of a puzzle from a book or paper'
              : '$count digit${count == 1 ? '' : 's'} entered',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: muted),
        ),
      ),
      NumberPad(
        gameState: widget.state,
        boardLayout: widget.settings.boardLayout,
        assistToggles: widget.state.assistToggles,
        showColorButton: false,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: count == 0 ? null : widget.onClear,
              icon: const Icon(Icons.clear_all),
              label: const Text('Clear'),
            ),
            FilledButton.icon(
              onPressed: count == 0 ? null : widget.onCheck,
              icon: const Icon(Icons.check),
              label: const Text('Check and play'),
            ),
          ],
        ),
      ),
    ];
  }

  /// Digits, arrows, Backspace or Delete, Escape, and undo/redo, as in a
  /// game.
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final state = widget.state;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final shortcut = keyboard.isControlPressed || keyboard.isMetaPressed;

    final id = key.keyId;
    int? digit;
    if (id >= LogicalKeyboardKey.digit1.keyId &&
        id <= LogicalKeyboardKey.digit9.keyId) {
      digit = id - LogicalKeyboardKey.digit0.keyId;
    } else if (id >= LogicalKeyboardKey.numpad1.keyId &&
        id <= LogicalKeyboardKey.numpad9.keyId) {
      digit = id - LogicalKeyboardKey.numpad0.keyId;
    }

    if (digit != null && !shortcut) {
      state.enterValue(digit);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      state.moveSelection(-1, 0);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      state.moveSelection(1, 0);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      state.moveSelection(0, -1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      state.moveSelection(0, 1);
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      state.clearCell();
    } else if (key == LogicalKeyboardKey.escape) {
      state.deselect();
    } else if (key == LogicalKeyboardKey.keyZ && shortcut) {
      keyboard.isShiftPressed ? state.redo() : state.undo();
    } else if (key == LogicalKeyboardKey.keyY && shortcut) {
      state.redo();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }
}
