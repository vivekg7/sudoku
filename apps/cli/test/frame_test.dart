import 'package:cli/src/frame.dart';
import 'package:cli/src/tui_renderer.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

const _givens =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

String _plain(String s) => s.replaceAll(RegExp(r'\x1B\[[0-9;?]*[A-Za-z]'), '');

RenderState _state({bool candidates = false, String? hint, String? status}) =>
    RenderState(
      board: Board.fromString(_givens),
      cursorRow: 0,
      cursorCol: 0,
      noteMode: false,
      showCandidates: candidates,
      timerText: '00:00',
      difficulty: Difficulty.medium,
      emptyCells: 51,
      statusMessage: status,
      hintText: hint,
      hintFooter: hint == null ? null : 'Keep thinking: more help in 9s.',
      quoteId: 1,
    );

void main() {
  group('text helpers', () {
    test('visibleWidth ignores ANSI escapes', () {
      expect(visibleWidth('\x1B[1m\x1B[48;5;25m 5 \x1B[0m┃'), 4);
    });

    test('truncate marks the cut', () {
      expect(truncate('hello world', 20), 'hello world');
      expect(truncate('hello world', 6), 'hello…');
    });

    test('wrap breaks on words and splits long ones', () {
      expect(wrap('aa bb cc', 5), ['aa bb', 'cc']);
      expect(wrap('abcdefgh', 3), ['abc', 'def', 'gh']);
      expect(wrap('', 10), ['']);
    });

    test('composeFrame redraws in place without clearing first', () {
      final frame = composeFrame(['one', 'two']);
      expect(frame, startsWith('\x1B[H'));
      expect(frame, isNot(contains('\x1B[2J')));
      expect(frame, contains('one\x1B[0m\x1B[K\r\ntwo'));
      expect(frame, endsWith('\x1B[J'));
      expect(frame, isNot(endsWith('\n\x1B[J')), reason: 'would scroll');
    });

    test('tooSmallLines states the needed and current size', () {
      final text = tooSmallLines((60, 41), 50, 20).map(_plain).join(' ');
      expect(text, contains('Need 60 x 41, have 50 x 20'));
    });
  });

  group('TuiRenderer.frameLines', () {
    final renderer = TuiRenderer();

    test('fits a plain board in 80 x 24 with the help bar', () {
      final lines = renderer.frameLines(_state(), 80, 24);
      expect(fits(lines, 80, 24), isTrue);
      final text = lines.map(_plain).join('\n');
      expect(text, contains('Empty: 51'));
      expect(text, contains('q:quit'));
    });

    test('keeps spacing and the quote when there is room', () {
      final lines = renderer.frameLines(_state(), 120, 50);
      expect(lines.map(_plain), contains(''));
      expect(lines.length, greaterThan(26));
    });

    test('drops the help bar before hiding a long hint', () {
      final hint = 'Look for ${'something ' * 12}';
      final lines = renderer.frameLines(_state(hint: hint), 80, 24);
      expect(fits(lines, 80, 24), isTrue);
      expect(lines.map(_plain).join(), contains('Look for'));
    });

    test('shows the candidate board when it fits', () {
      final lines = renderer.frameLines(_state(candidates: true), 100, 50);
      expect(fits(lines, 100, 50), isTrue);
      expect(lines.length, greaterThan(40));
    });

    test('falls back to the plain board when candidates do not fit', () {
      final lines = renderer.frameLines(_state(candidates: true), 80, 24);
      expect(fits(lines, 80, 24), isTrue);
      expect(
        lines.map(_plain).join('\n'),
        contains('Window too small to show candidates'),
      );
    });

    test('asks for a bigger window when even the plain board cannot fit', () {
      final lines = renderer.frameLines(_state(), 30, 10);
      expect(fits(lines, 30, 10), isTrue);
      expect(lines.map(_plain).join(' '), contains('Terminal too small'));
    });
  });
}
