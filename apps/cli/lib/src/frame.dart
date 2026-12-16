import 'dart:math';

import 'terminal.dart';

final _ansiPattern = RegExp(r'\x1B\[[0-9;?]*[A-Za-z]');

/// Number of terminal columns [s] occupies, ignoring ANSI escapes.
///
/// Counts UTF-16 code units, which is right for everything this UI draws
/// (ASCII, box drawing, the middle dot); wide CJK glyphs would be undercounted.
int visibleWidth(String s) => s.replaceAll(_ansiPattern, '').length;

/// Shortens plain (unstyled) [text] to at most [width] columns, marking the
/// cut with an ellipsis.
String truncate(String text, int width) {
  if (text.length <= width) return text;
  if (width <= 1) return text.substring(0, max(width, 0));
  return '${text.substring(0, width - 1)}…';
}

/// Word-wraps plain (unstyled) [text] to lines of at most [width] columns.
/// Words longer than a line are split.
List<String> wrap(String text, int width) {
  if (width < 1) return [text];
  final lines = <String>[];
  var line = '';
  for (var word in text.split(' ')) {
    while (word.length > width) {
      if (line.isNotEmpty) {
        lines.add(line);
        line = '';
      }
      lines.add(word.substring(0, width));
      word = word.substring(width);
    }
    if (line.isEmpty) {
      line = word;
    } else if (line.length + 1 + word.length <= width) {
      line = '$line $word';
    } else {
      lines.add(line);
      line = word;
    }
  }
  if (line.isNotEmpty || lines.isEmpty) lines.add(line);
  return lines;
}

/// Joins [lines] into one frame that redraws the screen in place.
///
/// The cursor goes home first and each line clears whatever was to its
/// right; the rest of the screen below is cleared at the end. Nothing is
/// blanked first, so there is no flicker, and no newline follows the last
/// line, so a frame exactly as tall as the window does not scroll it.
String composeFrame(List<String> lines) {
  final buf = StringBuffer('\x1B[H');
  for (var i = 0; i < lines.length; i++) {
    if (i > 0) buf.write('\r\n');
    buf
      ..write(lines[i])
      ..write(Ansi.reset)
      ..write(Ansi.clearLine);
  }
  buf.write(Ansi.clearBelow);
  return buf.toString();
}

/// Whether [lines] fit in a [width] x [height] window.
bool fits(List<String> lines, int width, int height) =>
    lines.length <= height && lines.every((l) => visibleWidth(l) <= width);

/// The columns and rows [lines] need.
(int, int) sizeOf(List<String> lines) =>
    (lines.fold(0, (w, l) => max(w, visibleWidth(l))), lines.length);

/// A frame asking the user to enlarge a window that cannot hold [needed]
/// columns x rows. [advice] can suggest a smaller view instead.
List<String> tooSmallLines(
  (int, int) needed,
  int width,
  int height, {
  String? advice,
}) {
  final (needW, needH) = needed;
  final text = [
    'Terminal too small.',
    'Need $needW x $needH, have $width x $height.',
    'Enlarge the window${advice == null ? '.' : ', or $advice.'}',
  ];
  final lines = [for (final t in text) ...wrap(t, max(width, 1))];
  return [
    for (final line in lines.take(max(height, 1)))
      '${Ansi.fgYellow}${truncate(line, max(width, 1))}${Ansi.reset}',
  ];
}
