import 'dart:async';
import 'dart:io';

import 'package:cli/src/classic_app.dart';
import 'package:cli/src/cli_options.dart';
import 'package:cli/src/puzzle_import.dart';
import 'package:cli/src/storage.dart';
import 'package:cli/src/terminal.dart';
import 'package:cli/src/tui_app.dart';
import 'package:cli/src/version.dart';
import 'package:sudoku_core/sudoku_core.dart';

Future<void> main(List<String> arguments) async {
  // Whatever goes wrong, give the user their terminal back before dying:
  // an uncaught error would otherwise leave it with echo off, no cursor
  // and the game still on screen.
  await runZonedGuarded(() => _run(arguments), (error, stack) {
    Terminal.restoreAll();
    stderr
      ..writeln('sudoku: unexpected error: $error')
      ..writeln(stack);
    exit(70); // EX_SOFTWARE
  });
}

Future<void> _run(List<String> arguments) async {
  final CliOptions options;
  try {
    options = CliOptions.parse(arguments);
  } on UsageException catch (e) {
    stderr
      ..writeln('Error: ${e.message}')
      ..writeln('Usage: sudoku [options]')
      ..writeln(CliOptions.parser.usage);
    await _finish(64); // EX_USAGE
  }

  if (options.help) {
    print('Sudoku CLI - play sudoku in the terminal.\n');
    print('Usage: sudoku [options]\n');
    print(CliOptions.parser.usage);
    print('\nGames and stats are kept in ${_describeDataDir()}.');
    await _finish(0);
  }

  if (options.version) {
    print('sudoku $cliVersion');
    await _finish(0);
  }

  if (options.pdf != null) {
    final ok = await exportPdf(
      outputPath: options.pdf!,
      difficulty: options.pdfDifficulty,
      count: options.count,
      includeHints: options.hints,
      includeRoughGrid: options.roughGrid,
      includeQuotes: options.quotes,
    );
    await _finish(ok ? 0 : 1);
  }

  final storage = _openStorage(options.saveFile);
  final notices = storage.migrateLegacyFiles(Directory.current.path);

  if (options.stats) {
    notices.forEach(print);
    ClassicApp(storage).showStats();
    await _finish(0);
  }

  // Decide what to play before touching the terminal, so errors print
  // normally.
  Puzzle? puzzle;
  SavedGame? saved;
  if (options.import != null) {
    try {
      puzzle = importPuzzle(options.import!);
    } on ImportException catch (e) {
      stderr.writeln('Error: ${e.message}');
      await _finish(65); // EX_DATAERR
    }
  } else if (options.load != null) {
    try {
      saved = Storage(
        savePath: options.load!,
        statsPath: storage.statsPath,
      ).readSave();
    } on StorageException catch (e) {
      stderr.writeln('Error: ${e.message}');
      await _finish(65);
    }
    if (saved == null) {
      stderr.writeln('Error: save file not found: ${options.load}');
      await _finish(66); // EX_NOINPUT
    }
    puzzle = saved.puzzle;
  }

  final useClassic =
      options.classic || !stdout.hasTerminal || !stdin.hasTerminal;

  if (useClassic) {
    notices.forEach(print);
    final app = ClassicApp(storage);
    if (puzzle != null) {
      app.play(puzzle, saved: saved);
    } else if (options.difficulty != null) {
      app.play(app.generate(options.difficulty!));
    } else {
      await app.runHome();
    }
    await _finish(0);
  }

  final app = TuiApp(storage);
  final List<String> after;
  if (puzzle != null || options.difficulty != null) {
    after = [
      ...notices,
      ...await app.runGame(
        difficulty: options.difficulty,
        puzzle: puzzle,
        saved: saved,
      ),
    ];
  } else {
    await app.runHome(notices: notices);
    after = const [];
  }
  after.forEach(print);
  await _finish(0);
}

Storage _openStorage(String? saveFile) {
  try {
    return Storage.inDataDir(resolveDataDir(), savePath: saveFile);
  } on StorageException catch (e) {
    if (saveFile == null) {
      stderr.writeln('Error: ${e.message}');
      exitCli(78); // EX_CONFIG
    }
    // No data directory, but the user chose a save file: keep stats with it.
    return Storage.inDataDir(
      File(saveFile).absolute.parent.path,
      savePath: saveFile,
    );
  }
}

String _describeDataDir() {
  try {
    return resolveDataDir();
  } on StorageException {
    return 'the directory of --save-file';
  }
}

/// Restores the terminal, flushes output and exits.
///
/// Exiting explicitly also stops a puzzle generation the user cancelled,
/// whose isolate would otherwise keep the process alive until it finished.
Future<Never> _finish(int code) async {
  Terminal.restoreAll();
  await Future.wait([stdout.flush(), stderr.flush()]);
  exit(code);
}
