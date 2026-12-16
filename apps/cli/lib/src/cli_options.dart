import 'package:args/args.dart';
import 'package:sudoku_core/sudoku_core.dart';

/// Bad command-line arguments; [message] is meant for the user.
class UsageException implements Exception {
  final String message;
  UsageException(this.message);

  @override
  String toString() => message;
}

/// What the user asked for on the command line.
class CliOptions {
  static const maxPdfCount = 20;

  final bool help;
  final bool version;
  final bool classic;

  /// Set only when `--difficulty` was given explicitly.
  final Difficulty? difficulty;
  final String? load;
  final String? saveFile;
  final String? import;
  final bool stats;
  final String? pdf;
  final int count;
  final bool hints;
  final bool roughGrid;
  final bool quotes;

  const CliOptions({
    this.help = false,
    this.version = false,
    this.classic = false,
    this.difficulty,
    this.load,
    this.saveFile,
    this.import,
    this.stats = false,
    this.pdf,
    this.count = 6,
    this.hints = true,
    this.roughGrid = false,
    this.quotes = true,
  });

  /// Difficulty for a PDF export: `--difficulty`, or Medium.
  Difficulty get pdfDifficulty => difficulty ?? Difficulty.medium;

  static final parser = ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Show usage')
    ..addFlag('version', negatable: false, help: 'Show the version')
    ..addFlag(
      'classic',
      negatable: false,
      help: 'Use classic line-based input mode',
    )
    ..addOption(
      'difficulty',
      abbr: 'd',
      allowed: [for (final d in Difficulty.values) d.name],
      help: 'Start a game (or PDF export) at this difficulty',
    )
    ..addOption('load', abbr: 'l', help: 'Load a saved game from a JSON file')
    ..addOption(
      'save-file',
      abbr: 's',
      help: 'Where to save games (default: save.json in the data directory)',
    )
    ..addOption(
      'import',
      help: 'Play an 81-character puzzle (digits, 0 or . for empty)',
    )
    ..addFlag('stats', negatable: false, help: 'Show accumulated stats')
    ..addOption('pdf', help: 'Generate printable puzzles into a PDF file')
    ..addOption(
      'count',
      defaultsTo: '6',
      help: 'Number of puzzles for PDF export (1-$maxPdfCount)',
    )
    ..addFlag(
      'hints',
      defaultsTo: true,
      help: 'Include solve-order hints in PDF',
    )
    ..addFlag(
      'rough-grid',
      negatable: false,
      help: 'Include rough work grid in PDF',
    )
    ..addFlag('quotes', defaultsTo: true, help: 'Include quotes in PDF');

  /// Parses [arguments], throwing [UsageException] if they make no sense.
  factory CliOptions.parse(List<String> arguments) {
    final ArgResults args;
    try {
      args = parser.parse(arguments);
    } on FormatException catch (e) {
      throw UsageException(e.message);
    }

    if (args.rest.isNotEmpty) {
      throw UsageException('Unexpected argument: ${args.rest.first}');
    }

    final modes = [
      for (final name in ['load', 'import', 'pdf'])
        if (args.option(name) != null) '--$name',
      if (args.flag('stats')) '--stats',
    ];
    if (modes.length > 1) {
      throw UsageException('${modes.join(' and ')} cannot be used together.');
    }

    final countText = args.option('count')!;
    final count = int.tryParse(countText);
    if (count == null || count < 1 || count > maxPdfCount) {
      throw UsageException(
        '--count must be a number from 1 to $maxPdfCount, not "$countText".',
      );
    }

    final difficulty = args.option('difficulty');
    return CliOptions(
      help: args.flag('help'),
      version: args.flag('version'),
      classic: args.flag('classic'),
      difficulty: difficulty == null
          ? null
          : Difficulty.values.byName(difficulty),
      load: args.option('load'),
      saveFile: args.option('save-file'),
      import: args.option('import'),
      stats: args.flag('stats'),
      pdf: args.option('pdf'),
      count: count,
      hints: args.flag('hints'),
      roughGrid: args.flag('rough-grid'),
      quotes: args.flag('quotes'),
    );
  }
}
