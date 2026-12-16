import 'dart:async';
import 'dart:io';

/// Logical key events parsed from raw terminal input.
sealed class KeyEvent {
  const KeyEvent();
}

final class ArrowKey extends KeyEvent {
  final Direction direction;
  const ArrowKey(this.direction);

  @override
  bool operator ==(Object other) =>
      other is ArrowKey && other.direction == direction;

  @override
  int get hashCode => direction.hashCode;

  @override
  String toString() => 'ArrowKey(${direction.name})';
}

enum Direction { up, down, left, right }

final class CharKey extends KeyEvent {
  final String char;
  const CharKey(this.char);

  @override
  bool operator ==(Object other) => other is CharKey && other.char == char;

  @override
  int get hashCode => char.hashCode;

  @override
  String toString() => 'CharKey($char)';
}

final class EnterKey extends KeyEvent {
  const EnterKey();

  @override
  String toString() => 'EnterKey';
}

/// Backspace or Delete: both clear a cell.
final class BackspaceKey extends KeyEvent {
  const BackspaceKey();

  @override
  String toString() => 'BackspaceKey';
}

final class EscapeKey extends KeyEvent {
  const EscapeKey();

  @override
  String toString() => 'EscapeKey';
}

/// Ctrl-C, whether it arrived as a byte or as SIGINT.
final class InterruptKey extends KeyEvent {
  const InterruptKey();

  @override
  String toString() => 'InterruptKey';
}

final class UnknownKey extends KeyEvent {
  const UnknownKey();

  @override
  String toString() => 'UnknownKey';
}

/// Turns raw terminal bytes into [KeyEvent]s.
///
/// Terminals send special keys as escape sequences: arrows are `ESC [ A`
/// (normal cursor mode) or `ESC O A` (application cursor mode), possibly
/// with modifier parameters such as `ESC [ 1 ; 5 A`. A read from stdin can
/// end in the middle of a sequence, so an incomplete one is held back until
/// the next [feed]. A lone `ESC` is ambiguous (the Esc key, or the start of a
/// sequence still in flight); the caller decides by calling [flush] once no
/// more bytes have arrived for a short while.
class KeyParser {
  /// Longest CSI sequence accepted before it is treated as garbage.
  static const _maxCsiLength = 32;

  final _pending = <int>[];

  /// Whether bytes are held back waiting for the rest of an escape sequence.
  bool get hasPending => _pending.isNotEmpty;

  /// Parses [bytes], returning every complete key they finish.
  List<KeyEvent> feed(List<int> bytes) {
    _pending.addAll(bytes);
    final events = <KeyEvent>[];
    var i = 0;
    while (i < _pending.length) {
      final consumed = _parseOne(i, events);
      if (consumed == 0) break; // Incomplete escape sequence: wait for more.
      i += consumed;
    }
    _pending.removeRange(0, i);
    return events;
  }

  /// Gives up waiting for the rest of a held-back sequence.
  ///
  /// The leading `ESC` becomes [EscapeKey]; whatever followed it is parsed
  /// as ordinary keys.
  List<KeyEvent> flush() {
    if (_pending.isEmpty) return const [];
    final rest = _pending.sublist(1);
    _pending.clear();
    final events = <KeyEvent>[const EscapeKey(), ...feed(rest)];
    return [...events, ...flush()];
  }

  /// Parses one key starting at [i]; returns the bytes consumed, or 0 if the
  /// sequence there is incomplete.
  int _parseOne(int i, List<KeyEvent> out) {
    final byte = _pending[i];

    if (byte == 0x1B) {
      if (i + 1 >= _pending.length) return 0;
      switch (_pending[i + 1]) {
        case 0x5B: // '[': CSI
          return _parseCsi(i, out);
        case 0x4F: // 'O': SS3, used for arrows in application cursor mode
          if (i + 2 >= _pending.length) return 0;
          out.add(_arrowFor(_pending[i + 2]) ?? const UnknownKey());
          return 3;
        default:
          // Esc pressed on its own, followed by another key in the same read
          // (or Alt+key, which terminals send the same way).
          out.add(const EscapeKey());
          return 1;
      }
    }

    out.add(switch (byte) {
      0x0D || 0x0A => const EnterKey(),
      0x7F || 0x08 => const BackspaceKey(),
      0x03 => const InterruptKey(),
      >= 0x20 && < 0x7F => CharKey(String.fromCharCode(byte)),
      _ => const UnknownKey(),
    });
    return 1;
  }

  /// Parses `ESC [ <parameters> <intermediates> <final byte>`.
  int _parseCsi(int i, List<KeyEvent> out) {
    final start = i + 2;
    for (var j = start; j < _pending.length; j++) {
      final c = _pending[j];
      if (c >= 0x40 && c <= 0x7E) {
        final params = String.fromCharCodes(_pending.sublist(start, j));
        out.add(_csiKey(params, c));
        return j - i + 1;
      }
      if (c < 0x20 || c > 0x3F || j - i >= _maxCsiLength) {
        // Not a valid CSI sequence: drop what we have and resume at [c].
        out.add(const UnknownKey());
        return j - i;
      }
    }
    return 0;
  }

  static KeyEvent _csiKey(String params, int finalByte) {
    if (finalByte == 0x7E) {
      // ESC [ 3 ~ is Delete; modifiers may follow as "3;5".
      return params.split(';').first == '3'
          ? const BackspaceKey()
          : const UnknownKey();
    }
    return _arrowFor(finalByte) ?? const UnknownKey();
  }

  static ArrowKey? _arrowFor(int finalByte) => switch (finalByte) {
    0x41 => const ArrowKey(Direction.up),
    0x42 => const ArrowKey(Direction.down),
    0x43 => const ArrowKey(Direction.right),
    0x44 => const ArrowKey(Direction.left),
    _ => null,
  };
}

/// Reads raw bytes from stdin (or [source]) and publishes them as a
/// broadcast stream of [KeyEvent]s.
///
/// stdin can only be listened to once per process, so one handler is
/// shared by every screen.
class InputHandler {
  /// How long to wait for the rest of an escape sequence before treating
  /// a lone `ESC` as the Esc key.
  final Duration escapeTimeout;

  final Stream<List<int>> _source;
  final _parser = KeyParser();
  final _controller = StreamController<KeyEvent>.broadcast();
  StreamSubscription<List<int>>? _subscription;
  Timer? _escapeTimer;

  InputHandler({
    Stream<List<int>>? source,
    this.escapeTimeout = const Duration(milliseconds: 100),
  }) : _source = source ?? stdin;

  /// Parsed key events.
  Stream<KeyEvent> get keys => _controller.stream;

  /// Waits for the next key.
  Future<KeyEvent> nextKey() => keys.first;

  /// Starts listening. Safe to call more than once.
  void start() {
    _subscription ??= _source.listen(_onBytes);
  }

  /// Publishes [event] as if it had been typed, e.g. Ctrl-C delivered as
  /// SIGINT rather than as a byte.
  void inject(KeyEvent event) => _emit([event]);

  /// Stops listening for good.
  Future<void> stop() async {
    _escapeTimer?.cancel();
    await _subscription?.cancel();
    _subscription = null;
    await _controller.close();
  }

  void _onBytes(List<int> bytes) {
    _escapeTimer?.cancel();
    _emit(_parser.feed(bytes));
    if (_parser.hasPending) {
      _escapeTimer = Timer(escapeTimeout, () => _emit(_parser.flush()));
    }
  }

  void _emit(List<KeyEvent> events) {
    for (final event in events) {
      if (_controller.isClosed) return;
      _controller.add(event);
    }
  }
}
