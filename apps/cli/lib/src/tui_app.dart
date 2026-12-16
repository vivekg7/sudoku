import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:sudoku_pdf/sudoku_pdf.dart';

import 'frame.dart';
import 'generation.dart';
import 'homepage.dart';
import 'input_handler.dart';
import 'pdf_service.dart';
import 'reports.dart';
import 'storage.dart';
import 'terminal.dart';
import 'tui_game.dart';

/// The full-screen terminal UI: menu, games and every prompt in between.
///
/// Everything happens on the alternate screen through one [Terminal] and
/// one [InputHandler], so the terminal never drops back to line mode
/// mid-session and stdin is only ever read one way.
class TuiApp {
  final Storage storage;
  final Terminal _terminal = Terminal();
  final InputHandler _input = InputHandler();
  StreamSubscription<void>? _interrupts;

  /// Shown under the menu next time it appears (then cleared).
  final List<String> _notices = [];

  TuiApp(this.storage);

  /// Shows the menu until the user quits. [notices] are shown under it the
  /// first time.
  Future<void> runHome({List<String> notices = const []}) => _session(() async {
    _notices.addAll(notices);
    while (true) {
      final notices = List.of(_notices);
      _notices.clear();
      final action = await TuiHomepage(
        terminal: _terminal,
        input: _input,
        notices: notices,
      ).show();

      switch (action) {
        case NewGameAction(:final difficulty):
          final puzzle = await _generate(difficulty);
          if (puzzle != null) await _play(puzzle);
        case LoadGameAction():
          await _loadAndPlay();
        case ExportPdfAction():
          await _exportPdf(action);
        case ViewStatsAction():
          await _showStats();
        case QuitAction():
          return;
      }
    }
  });

  /// Plays one game and returns: `--difficulty`, `--import` and `--load`.
  /// Exactly one of [difficulty] and [puzzle] is given; [saved] carries a
  /// loaded game's progress.
  Future<List<String>> runGame({
    Difficulty? difficulty,
    Puzzle? puzzle,
    SavedGame? saved,
  }) async {
    await _session(() async {
      final game = puzzle ?? await _generate(difficulty!);
      if (game != null) await _play(game, saved: saved);
    });
    return List.of(_notices);
  }

  Future<void> _session(Future<void> Function() body) async {
    _terminal.init();
    _input.start();
    // Ctrl-C reaches us as SIGINT (the terminal still generates signals in
    // this mode); hand it to the current screen as a key.
    _interrupts = _terminal.interrupts.listen(
      (_) => _input.inject(const InterruptKey()),
    );
    try {
      await body();
    } finally {
      await _interrupts?.cancel();
      _terminal.dispose();
    }
  }

  // -- Games --

  Future<void> _play(Puzzle puzzle, {SavedGame? saved}) async {
    final game = TuiGame(
      puzzle,
      terminal: _terminal,
      input: _input,
      initialElapsedSeconds: saved?.entry.elapsedSeconds ?? 0,
      hintsByLevel: saved?.entry.hintsByLevel ?? const {},
      hintsByStrategy: saved?.entry.hintsByStrategy ?? const {},
      mistakeCount: saved?.entry.mistakeCount ?? 0,
    );
    await game.run();

    if (puzzle.isSolved) {
      _forgetSaveOf(puzzle);
    } else if (await _confirm('Save this game to finish later?')) {
      await _save(game);
    }

    try {
      storage.recordStats(game.toGameStats());
    } on StorageException catch (e) {
      _notices.add('Stats for this game were not recorded: $e');
    }

    if (game.analysis != null) {
      await _page(analysisLines(game.analysis!));
    }
  }

  Future<void> _save(TuiGame game) async {
    final SavedGame? existing;
    try {
      existing = storage.readSave();
    } on StorageException {
      if (!await _confirm("The existing save can't be read. Replace it?")) {
        _notices.add('Game not saved.');
        return;
      }
      return _write(game);
    }
    if (existing != null &&
        !existing.isSamePuzzle(game.puzzle) &&
        !await _confirm('Replace your saved game (${existing.summary})?')) {
      _notices.add('Game not saved; your earlier save is unchanged.');
      return;
    }
    _write(game);
  }

  void _write(TuiGame game) {
    try {
      storage.writeSave(
        game.puzzle,
        elapsedSeconds: game.elapsedSeconds,
        hintsByLevel: game.hintsByLevel,
        hintsByStrategy: game.hintsByStrategy,
        mistakeCount: game.mistakeCount,
      );
      _notices.add('Game saved to ${storage.savePath}.');
    } on FileSystemException catch (e) {
      _notices.add('Could not save the game: ${e.message} (${e.path}).');
    }
  }

  /// A finished puzzle no longer needs its save.
  void _forgetSaveOf(Puzzle puzzle) {
    try {
      if (storage.readSave()?.isSamePuzzle(puzzle) ?? false) {
        storage.deleteSave();
      }
    } on StorageException {
      // Not ours to delete if we can't even read it.
    }
  }

  Future<void> _loadAndPlay() async {
    final SavedGame? saved;
    try {
      saved = storage.readSave();
    } on StorageException catch (e) {
      _notices.add(e.message);
      return;
    }
    if (saved == null) {
      _notices.add('No saved game yet.');
      return;
    }
    await _play(saved.puzzle, saved: saved);
  }

  /// Generates a puzzle while showing progress; null if the user cancels.
  Future<Puzzle?> _generate(Difficulty difficulty) async {
    final cancelled = Completer<void>();
    final keys = _input.keys.listen((key) {
      if (key case EscapeKey() || InterruptKey() || CharKey(char: 'q')) {
        if (!cancelled.isCompleted) cancelled.complete();
      }
    });
    void draw() => _show([
      '',
      '  Generating a ${difficulty.label} puzzle...',
      '',
      '${Ansi.fgGray}  Esc to cancel${Ansi.reset}',
    ]);
    final resizes = _terminal.resizes.listen((_) => draw());
    draw();
    try {
      // The isolate can't be stopped; on cancel its result is just ignored.
      return await Future.any<Puzzle?>([
        generatePuzzle(difficulty),
        cancelled.future.then((_) => null),
      ]);
    } finally {
      await keys.cancel();
      await resizes.cancel();
    }
  }

  // -- Menu actions --

  Future<void> _exportPdf(ExportPdfAction action) async {
    var done = 0;
    void draw() => _show([
      '',
      '  Export PDF: ${action.count} ${action.difficulty.label} puzzles',
      '',
      done < action.count
          ? '  Generating puzzle ${done + 1} of ${action.count}...'
          : '  Building the PDF...',
    ]);
    final resizes = _terminal.resizes.listen((_) => draw());
    draw();
    try {
      await CliPdfService().generateAndSave(
        action.outputPath,
        count: action.count,
        difficulty: action.difficulty,
        includeHints: action.includeHints,
        includeRoughGrid: action.includeRoughGrid,
        includeQuotes: action.includeQuotes,
        onProgress: (completed) {
          done = completed;
          draw();
        },
      );
      final pages = sudokuPdfPageCount(
        action.count,
        includeHints: action.includeHints,
      );
      _notices.add(
        'Wrote ${File(action.outputPath).absolute.path} '
        '(${action.count} puzzles, $pages pages).',
      );
    } on FileSystemException catch (e) {
      _notices.add('Could not write the PDF: ${e.message} (${e.path}).');
    } finally {
      await resizes.cancel();
    }
  }

  Future<void> _showStats() async {
    try {
      await _page(statsLines(storage.readStats()));
    } on StorageException catch (e) {
      await _page([e.message]);
    }
  }

  // -- Screens --

  /// Asks a yes/no [question]. y is yes; n, Esc and Ctrl-C are no.
  Future<bool> _confirm(String question) async {
    void draw() => _show([
      '',
      ...[for (final l in wrap(question, _terminal.width - 2)) '  $l'],
      '',
      '${Ansi.bold}${Ansi.fgYellow}  (y/n)${Ansi.reset}',
    ]);
    final resizes = _terminal.resizes.listen((_) => draw());
    draw();
    try {
      await for (final key in _input.keys) {
        switch (key) {
          case CharKey(:final char) when char.toLowerCase() == 'y':
            return true;
          case CharKey(:final char) when char.toLowerCase() == 'n':
            return false;
          case EscapeKey() || InterruptKey():
            return false;
          default:
            continue;
        }
      }
      return false;
    } finally {
      await resizes.cancel();
    }
  }

  /// Shows [text] a screenful at a time until a key other than a scroll key
  /// is pressed.
  Future<void> _page(List<String> text) async {
    var top = 0;
    late List<String> lines;
    late int bodyHeight;

    void draw() {
      final width = _terminal.width;
      lines = [
        for (final t in text) ...wrap(t, max(width - 2, 1)).map((l) => '  $l'),
      ];
      bodyHeight = max(_terminal.height - 2, 1);
      top = top.clamp(0, max(lines.length - bodyHeight, 0));
      final scrolls = lines.length > bodyHeight;
      _terminal.write(
        composeFrame([
          ...lines.skip(top).take(bodyHeight),
          '',
          '${Ansi.fgGray}  '
              '${scrolls ? 'Up/Down to scroll, any other key to continue' : 'Press any key to continue'}'
              '${Ansi.reset}',
        ]),
      );
    }

    final resizes = _terminal.resizes.listen((_) => draw());
    draw();
    try {
      await for (final key in _input.keys) {
        switch (key) {
          case ArrowKey(direction: Direction.up) || CharKey(char: 'k'):
            top--;
          case ArrowKey(direction: Direction.down) || CharKey(char: 'j'):
            top++;
          case CharKey(char: ' ') when top + bodyHeight < lines.length:
            top += bodyHeight;
          case UnknownKey():
            continue;
          default:
            return;
        }
        draw();
      }
    } finally {
      await resizes.cancel();
    }
  }

  void _show(List<String> lines) {
    final width = _terminal.width;
    _terminal.write(
      composeFrame([
        for (final l in lines.take(_terminal.height))
          visibleWidth(l) <= width ? l : truncate(l, width),
      ]),
    );
  }
}
