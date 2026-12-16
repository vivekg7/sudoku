import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Handles a key press in a training screen. Returns true when the key did
/// something, so the event stops there.
typedef TrainingKeyHandler = bool Function(LogicalKeyboardKey key);

/// The digit a key types (top row or numpad), or null.
int? digitForKey(LogicalKeyboardKey key) {
  const digits = [
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  const numpad = [
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];
  final i = digits.indexOf(key);
  if (i >= 0) return i;
  final j = numpad.indexOf(key);
  return j >= 0 ? j : null;
}

/// Whether [key] confirms (Enter, numpad Enter).
bool isConfirmKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter;

/// Whether [key] erases (Backspace, Delete).
bool isEraseKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete;

/// The (row, column) step an arrow key moves by, or null.
(int, int)? arrowDelta(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.arrowUp => (-1, 0),
  LogicalKeyboardKey.arrowDown => (1, 0),
  LogicalKeyboardKey.arrowLeft => (0, -1),
  LogicalKeyboardKey.arrowRight => (0, 1),
  _ => null,
};

/// Moves a board cursor one step in [delta]'s direction, skipping cells
/// that [selectable] rejects. Starts from the first selectable cell when
/// [from] is null; stays put when nothing selectable lies that way.
(int, int)? moveBoardCursor(
  (int, int)? from,
  (int, int) delta, {
  bool Function(int row, int col)? selectable,
}) {
  final ok = selectable ?? (_, _) => true;
  if (from == null) {
    for (var i = 0; i < 81; i++) {
      if (ok(i ~/ 9, i % 9)) return (i ~/ 9, i % 9);
    }
    return null;
  }
  var (row, col) = from;
  final (dr, dc) = delta;
  while (true) {
    row += dr;
    col += dc;
    if (row < 0 || row > 8 || col < 0 || col > 8) return from;
    if (ok(row, col)) return (row, col);
  }
}

/// Routes hardware keys to [onKey] for everything below it.
///
/// Enter and Space are only taken when no button inside has focus, so a
/// keyboard user who tabbed to a button still activates that button. Escape
/// falls back to [onEscape] when [onKey] does not use it.
class TrainingKeyboard extends StatefulWidget {
  final TrainingKeyHandler? onKey;
  final VoidCallback? onEscape;
  final Widget child;

  const TrainingKeyboard({
    super.key,
    this.onKey,
    this.onEscape,
    required this.child,
  });

  @override
  State<TrainingKeyboard> createState() => _TrainingKeyboardState();
}

class _TrainingKeyboardState extends State<TrainingKeyboard> {
  final _node = FocusNode(debugLabel: 'TrainingKeyboard');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final activatesFocused =
        isConfirmKey(key) || key == LogicalKeyboardKey.space;
    if (activatesFocused && FocusManager.instance.primaryFocus != _node) {
      return KeyEventResult.ignored;
    }
    if (widget.onKey?.call(key) ?? false) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.escape && widget.onEscape != null) {
      widget.onEscape!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: widget.child,
    );
  }
}
