import 'dart:async';
import 'dart:io';

/// Owns the terminal while a full-screen UI is showing: raw input, the
/// alternate screen, a hidden cursor, and the signals that must not leave
/// the terminal in that state.
///
/// Every way out of the program goes through [restoreAll] (see
/// [exitCli]), so echo, line mode, the cursor and the user's original
/// screen come back however the program ends: normal exit, an uncaught
/// error, SIGTERM/SIGHUP, or repeated Ctrl-C.
class Terminal {
  static final _active = <Terminal>{};

  /// Ctrl-C presses this close together force an exit, in case the UI is
  /// stuck and not reacting to them.
  static const _panicWindow = Duration(seconds: 1);
  static const _panicPresses = 3;

  final IOSink _out;
  bool _rawMode = false;
  final _subscriptions = <StreamSubscription<ProcessSignal>>[];
  final _interrupts = StreamController<void>.broadcast();
  final _resizes = StreamController<void>.broadcast();
  final _recentInterrupts = <DateTime>[];
  Timer? _resizePoll;
  (int, int)? _lastSize;

  /// A terminal drawing to [output] (stdout by default).
  Terminal({IOSink? output}) : _out = output ?? stdout;

  /// Ctrl-C while in raw mode. The UI decides what it means (usually "quit,
  /// with confirmation"); three presses within a second exit regardless.
  Stream<void> get interrupts => _interrupts.stream;

  /// The window changed size while in raw mode.
  Stream<void> get resizes => _resizes.stream;

  /// Whether we're currently in raw mode.
  bool get isRawMode => _rawMode;

  /// Switches to the alternate screen, hides the cursor and puts stdin in
  /// raw mode.
  void init() {
    if (_rawMode) return;
    _rawMode = true;
    _active.add(this);
    if (stdin.hasTerminal) {
      // On Windows echo must be off before line mode can be turned off.
      stdin.echoMode = false;
      stdin.lineMode = false;
    }
    _out.write('\x1B[?1049h\x1B[?25l\x1B[2J\x1B[H');
    _watchSignals();
  }

  /// Leaves the alternate screen and restores the cursor and line input.
  /// Safe to call more than once, and from any exit path.
  void dispose() {
    if (!_rawMode) return;
    _rawMode = false;
    _active.remove(this);
    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
    _resizePoll?.cancel();
    _out.write('\x1B[0m\x1B[?25h\x1B[?1049l');
    if (stdin.hasTerminal) {
      try {
        // On Windows line mode must be on before echo can be turned on.
        stdin.lineMode = true;
        stdin.echoMode = true;
      } on StdinException {
        // The terminal is gone (e.g. SIGHUP); nothing left to restore.
      }
    }
  }

  /// Restores every terminal still in raw mode.
  static void restoreAll() {
    for (final t in _active.toList()) {
      t.dispose();
    }
  }

  /// Clears the screen and moves the cursor to the top-left.
  void clear() => _out.write('\x1B[2J\x1B[H');

  /// Writes a full frame in one call.
  void write(String frame) => _out.write(frame);

  /// Terminal width in columns (80 if unknown).
  int get width => _isTty ? stdout.terminalColumns : 80;

  /// Terminal height in rows (24 if unknown).
  int get height => _isTty ? stdout.terminalLines : 24;

  bool get _isTty => identical(_out, stdout) && stdout.hasTerminal;

  void _watchSignals() {
    _subscriptions.add(ProcessSignal.sigint.watch().listen(_onInterrupt));
    if (Platform.isWindows) {
      // No SIGWINCH on Windows: poll the console size instead.
      _lastSize = (width, height);
      _resizePoll = Timer.periodic(const Duration(milliseconds: 500), (_) {
        final size = (width, height);
        if (size != _lastSize) {
          _lastSize = size;
          _resizes.add(null);
        }
      });
      return;
    }
    _subscriptions
      ..add(ProcessSignal.sigwinch.watch().listen((_) => _resizes.add(null)))
      ..add(ProcessSignal.sigterm.watch().listen((_) => exitCli(143)))
      ..add(ProcessSignal.sighup.watch().listen((_) => exitCli(129)));
  }

  void _onInterrupt(ProcessSignal _) {
    final now = DateTime.now();
    _recentInterrupts
      ..add(now)
      ..removeWhere((t) => now.difference(t) > _panicWindow);
    if (_recentInterrupts.length >= _panicPresses || !_interrupts.hasListener) {
      exitCli(130);
    }
    _interrupts.add(null);
  }
}

/// Restores the terminal and exits with [code].
///
/// Use this instead of `exit` anywhere the terminal might be in raw mode:
/// `exit` skips `finally` blocks, so nothing else would restore it.
Never exitCli(int code) {
  Terminal.restoreAll();
  exit(code);
}

/// ANSI escape code constants.
class Ansi {
  static const reset = '\x1B[0m';
  static const bold = '\x1B[1m';
  static const dim = '\x1B[2m';

  /// Clears from the cursor to the end of the line.
  static const clearLine = '\x1B[K';

  /// Clears from the cursor to the end of the screen.
  static const clearBelow = '\x1B[J';

  // Foreground colors
  static const fgWhite = '\x1B[37m';
  static const fgCyan = '\x1B[36m';
  static const fgRed = '\x1B[31m';
  static const fgGreen = '\x1B[32m';
  static const fgYellow = '\x1B[33m';
  static const fgGray = '\x1B[90m';

  // 256-color backgrounds
  static const bgDefault = '\x1B[48;5;234m'; // Very dark gray
  static const bgGiven = '\x1B[48;5;236m'; // Slightly lighter
  static const bgSelected = '\x1B[48;5;25m'; // Blue
  static const bgRelated = '\x1B[48;5;235m'; // Subtle highlight
  static const bgSameDigit = '\x1B[48;5;237m'; // Subtle emphasis
  static const bgError = '\x1B[48;5;52m'; // Dark red
  static const bgHint = '\x1B[48;5;22m'; // Dark green
  static const bgPaused = '\x1B[48;5;238m'; // Paused overlay

  // Box drawing
  static const boxHorizontal = '─';
  static const boxVertical = '│';
  static const boxTopLeft = '┌';
  static const boxTopRight = '┐';
  static const boxBottomLeft = '└';
  static const boxBottomRight = '┘';
  static const boxTeeDown = '┬';
  static const boxTeeUp = '┴';
  static const boxTeeRight = '├';
  static const boxTeeLeft = '┤';
  static const boxCross = '┼';
  static const boxThickHorizontal = '━';
  static const boxThickVertical = '┃';
  static const boxThickTopLeft = '┏';
  static const boxThickTopRight = '┓';
  static const boxThickBottomLeft = '┗';
  static const boxThickBottomRight = '┛';
  static const boxThickTeeDown = '┳';
  static const boxThickTeeUp = '┻';
  static const boxThickTeeRight = '┣';
  static const boxThickTeeLeft = '┫';
  static const boxThickCross = '╋';
}
