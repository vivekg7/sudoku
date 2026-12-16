import 'dart:async';

import 'package:cli/src/input_handler.dart';
import 'package:test/test.dart';

const _up = ArrowKey(Direction.up);
const _down = ArrowKey(Direction.down);
const _right = ArrowKey(Direction.right);
const _left = ArrowKey(Direction.left);

List<KeyEvent> _parse(String input) => KeyParser().feed(input.codeUnits);

void main() {
  group('KeyParser', () {
    test('parses printable characters, Enter, Backspace and Ctrl-C', () {
      expect(_parse('a5 '), [
        const CharKey('a'),
        const CharKey('5'),
        const CharKey(' '),
      ]);
      expect(_parse('\r\n'), [const EnterKey(), const EnterKey()]);
      expect(_parse('\x7F\x08'), [const BackspaceKey(), const BackspaceKey()]);
      expect(_parse('\x03'), [const InterruptKey()]);
      expect(_parse('\t'), [const UnknownKey()]);
    });

    test('parses CSI arrows', () {
      expect(_parse('\x1B[A\x1B[B\x1B[C\x1B[D'), [_up, _down, _right, _left]);
    });

    test('parses SS3 arrows from application cursor mode', () {
      expect(_parse('\x1BOA\x1BOB\x1BOC\x1BOD'), [_up, _down, _right, _left]);
    });

    test('parses arrows with modifier parameters', () {
      expect(_parse('\x1B[1;5A\x1B[1;2D'), [_up, _left]);
    });

    test('parses Delete as Backspace, with or without modifiers', () {
      expect(_parse('\x1B[3~'), [const BackspaceKey()]);
      expect(_parse('\x1B[3;5~'), [const BackspaceKey()]);
    });

    test('reports other sequences as unknown without leaking bytes', () {
      // Home, F5, Shift-Tab, F1 (SS3).
      expect(_parse('\x1B[H\x1B[15~\x1B[Z\x1BOP'), [
        const UnknownKey(),
        const UnknownKey(),
        const UnknownKey(),
        const UnknownKey(),
      ]);
    });

    test('keys around a sequence in the same read', () {
      expect(_parse('h\x1B[Aq'), [const CharKey('h'), _up, const CharKey('q')]);
    });

    test('Esc followed by a key in the same read is Esc then that key', () {
      expect(_parse('\x1Bq'), [const EscapeKey(), const CharKey('q')]);
      expect(_parse('\x1B\x1B[A'), [const EscapeKey(), _up]);
    });

    test('holds back a sequence split across reads', () {
      final parser = KeyParser();
      expect(parser.feed([0x1B]), isEmpty);
      expect(parser.hasPending, isTrue);
      expect(parser.feed('[A'.codeUnits), [_up]);
      expect(parser.hasPending, isFalse);
    });

    test('holds back a sequence split after the introducer', () {
      final parser = KeyParser();
      expect(parser.feed('\x1B['.codeUnits), isEmpty);
      expect(parser.feed('1;5'.codeUnits), isEmpty);
      expect(parser.feed('C5'.codeUnits), [_right, const CharKey('5')]);
    });

    test('holds back an SS3 sequence split across reads', () {
      final parser = KeyParser();
      expect(parser.feed('x\x1BO'.codeUnits), [const CharKey('x')]);
      expect(parser.feed('B'.codeUnits), [_down]);
    });

    test('flush turns a lone held-back ESC into the Esc key', () {
      final parser = KeyParser();
      expect(parser.feed([0x1B]), isEmpty);
      expect(parser.flush(), [const EscapeKey()]);
      expect(parser.hasPending, isFalse);
      expect(parser.flush(), isEmpty);
    });

    test('flush replays what followed an abandoned introducer', () {
      final parser = KeyParser();
      expect(parser.feed('\x1BO'.codeUnits), isEmpty);
      expect(parser.flush(), [const EscapeKey(), const CharKey('O')]);
    });

    test('abandons a malformed CSI sequence and keeps the next key', () {
      expect(_parse('\x1B[1\rq'), [
        const UnknownKey(),
        const EnterKey(),
        const CharKey('q'),
      ]);
    });

    test('abandons an endless CSI sequence', () {
      final events = _parse('\x1B[${'1' * 40}A');
      expect(events.first, const UnknownKey());
      expect(events, isNot(contains(_up)));
    });
  });

  group('InputHandler', () {
    late StreamController<List<int>> source;
    late InputHandler input;
    late List<KeyEvent> events;

    setUp(() {
      source = StreamController<List<int>>();
      input = InputHandler(
        source: source.stream,
        escapeTimeout: const Duration(milliseconds: 20),
      )..start();
      events = [];
      input.keys.listen(events.add);
    });

    tearDown(() => input.stop());

    Future<void> pump([int ms = 0]) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    test('joins an arrow split across two reads', () async {
      source.add([0x1B]);
      await pump();
      source.add('[A'.codeUnits);
      await pump(40);
      expect(events, [_up]);
    });

    test('emits a lone ESC after the timeout', () async {
      source.add([0x1B]);
      await pump();
      expect(events, isEmpty);
      await pump(40);
      expect(events, [const EscapeKey()]);
    });

    test('inject publishes a synthetic key', () async {
      input.inject(const InterruptKey());
      await pump();
      expect(events, [const InterruptKey()]);
    });
  });
}
