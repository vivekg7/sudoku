import 'dart:io';

import 'package:sudoku_core/sudoku_core.dart';
import 'package:sudoku_pdf/sudoku_pdf.dart';

import 'game.dart';
import 'generation.dart';
import 'homepage.dart';
import 'pdf_service.dart';
import 'reports.dart';
import 'storage.dart';

/// Line-based mode: `--classic`, or whenever stdout isn't a terminal.
class ClassicApp {
  final Storage storage;

  ClassicApp(this.storage);

  /// Shows the numbered menu until the user quits.
  Future<void> runHome() async {
    while (true) {
      switch (ClassicHomepage().show()) {
        case NewGameAction(:final difficulty):
          play(generate(difficulty));
        case LoadGameAction():
          final saved = loadSave();
          if (saved != null) play(saved.puzzle, saved: saved);
        case final ExportPdfAction action:
          await exportPdf(
            outputPath: action.outputPath,
            difficulty: action.difficulty,
            count: action.count,
            includeHints: action.includeHints,
            includeRoughGrid: action.includeRoughGrid,
            includeQuotes: action.includeQuotes,
          );
        case ViewStatsAction():
          showStats();
        case QuitAction():
          return;
      }
    }
  }

  Puzzle generate(Difficulty difficulty) {
    print('Generating ${difficulty.label} puzzle...');
    return generatePuzzleSync(difficulty);
  }

  /// The saved game, or null (after telling the user why) if there is none.
  SavedGame? loadSave() {
    try {
      final saved = storage.readSave();
      if (saved == null) {
        print('No saved game yet.');
        return null;
      }
      print(
        'Loaded saved game (${saved.puzzle.difficulty.label}, '
        '${formatSeconds(saved.entry.elapsedSeconds)} elapsed).',
      );
      return saved;
    } on StorageException catch (e) {
      print(e.message);
      return null;
    }
  }

  /// Plays [puzzle], then offers to save it and records stats.
  void play(Puzzle puzzle, {SavedGame? saved}) {
    final game = Game(
      puzzle,
      initialElapsedSeconds: saved?.entry.elapsedSeconds ?? 0,
      hintsByLevel: saved?.entry.hintsByLevel ?? const {},
      hintsByStrategy: saved?.entry.hintsByStrategy ?? const {},
      mistakeCount: saved?.entry.mistakeCount ?? 0,
    );
    game.run();

    if (puzzle.isSolved) {
      _forgetSaveOf(puzzle);
    } else if (_ask('Save game?')) {
      _save(game);
    }

    try {
      storage.recordStats(game.toGameStats());
    } on StorageException catch (e) {
      print('Stats for this game were not recorded: $e');
    }
  }

  void _save(Game game) {
    try {
      final existing = storage.readSave();
      if (existing != null &&
          !existing.isSamePuzzle(game.puzzle) &&
          !_ask('Replace your saved game (${existing.summary})?')) {
        print('Game not saved; your earlier save is unchanged.');
        return;
      }
    } on StorageException {
      if (!_ask("The existing save can't be read. Replace it?")) {
        print('Game not saved.');
        return;
      }
    }
    try {
      storage.writeSave(
        game.puzzle,
        elapsedSeconds: game.elapsedSeconds,
        hintsByLevel: game.hintsByLevel,
        hintsByStrategy: game.hintsByStrategy,
        mistakeCount: game.mistakeCount,
      );
      print('Game saved to ${storage.savePath}.');
    } on FileSystemException catch (e) {
      print('Could not save the game: ${e.message} (${e.path}).');
    }
  }

  void _forgetSaveOf(Puzzle puzzle) {
    try {
      if (storage.readSave()?.isSamePuzzle(puzzle) ?? false) {
        storage.deleteSave();
      }
    } on StorageException {
      // Not ours to delete if we can't even read it.
    }
  }

  void showStats() {
    try {
      statsLines(storage.readStats()).forEach(print);
    } on StorageException catch (e) {
      print(e.message);
    }
  }

  /// Asks a yes/no [question]; anything but y (including end of input)
  /// is no.
  static bool _ask(String question) {
    stdout.write('$question (y/n): ');
    return stdin.readLineSync()?.trim().toLowerCase() == 'y';
  }
}

/// Generates puzzles into a PDF, printing progress. Returns false if the
/// file couldn't be written.
Future<bool> exportPdf({
  required String outputPath,
  required Difficulty difficulty,
  required int count,
  required bool includeHints,
  required bool includeRoughGrid,
  required bool includeQuotes,
}) async {
  print('Generating $count ${difficulty.label} puzzles...');
  try {
    await CliPdfService().generateAndSave(
      outputPath,
      count: count,
      difficulty: difficulty,
      includeRoughGrid: includeRoughGrid,
      includeHints: includeHints,
      includeQuotes: includeQuotes,
      onProgress: (completed) {
        if (stdout.hasTerminal) stdout.write('\r  Puzzle $completed/$count');
      },
    );
  } on FileSystemException catch (e) {
    if (stdout.hasTerminal) print('');
    stderr.writeln('Could not write the PDF: ${e.message} (${e.path}).');
    return false;
  }
  if (stdout.hasTerminal) print('');
  final pages = sudokuPdfPageCount(count, includeHints: includeHints);
  print('Wrote $outputPath ($count puzzles, $pages pages).');
  return true;
}
