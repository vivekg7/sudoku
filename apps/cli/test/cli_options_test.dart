import 'dart:io';

import 'package:cli/src/cli_options.dart';
import 'package:cli/src/version.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

Matcher _usage(String message) => throwsA(
  isA<UsageException>().having((e) => e.message, 'message', contains(message)),
);

void main() {
  test('defaults to the menu', () {
    final o = CliOptions.parse([]);
    expect(o.difficulty, isNull);
    expect(o.saveFile, isNull);
    expect(o.count, 6);
    expect(o.hints, isTrue);
    expect(o.quotes, isTrue);
    expect(o.roughGrid, isFalse);
    expect(o.pdfDifficulty, Difficulty.medium);
  });

  test('parses a direct game and save file', () {
    final o = CliOptions.parse([
      '-d',
      'expert',
      '-s',
      'game.json',
      '--classic',
    ]);
    expect(o.difficulty, Difficulty.expert);
    expect(o.saveFile, 'game.json');
    expect(o.classic, isTrue);
  });

  test('parses PDF export options', () {
    final o = CliOptions.parse([
      '--pdf',
      'out.pdf',
      '--count',
      '12',
      '--no-hints',
      '--rough-grid',
      '--no-quotes',
      '-d',
      'hard',
    ]);
    expect(o.pdf, 'out.pdf');
    expect(o.count, 12);
    expect(o.hints, isFalse);
    expect(o.roughGrid, isTrue);
    expect(o.quotes, isFalse);
    expect(o.pdfDifficulty, Difficulty.hard);
  });

  test('parses --version and --help', () {
    expect(CliOptions.parse(['--version']).version, isTrue);
    expect(CliOptions.parse(['-h']).help, isTrue);
  });

  test('rejects a bad --count instead of silently using 6', () {
    expect(() => CliOptions.parse(['--count', 'abc']), _usage('"abc"'));
    expect(() => CliOptions.parse(['--count', '0']), _usage('1 to 20'));
    expect(() => CliOptions.parse(['--count', '21']), _usage('1 to 20'));
  });

  test('rejects unknown options, difficulties and stray arguments', () {
    expect(() => CliOptions.parse(['--nope']), throwsA(isA<UsageException>()));
    expect(
      () => CliOptions.parse(['-d', 'impossible']),
      throwsA(isA<UsageException>()),
    );
    expect(() => CliOptions.parse(['medium']), _usage('Unexpected argument'));
  });

  test('rejects conflicting modes', () {
    expect(
      () => CliOptions.parse(['--load', 'a.json', '--import', '0' * 81]),
      _usage('--load and --import cannot be used together'),
    );
    expect(
      () => CliOptions.parse(['--stats', '--pdf', 'x.pdf']),
      _usage('cannot be used together'),
    );
  });

  test('version matches the app release it ships with', () {
    // The release process bumps both; this catches forgetting the CLI.
    final pubspec = File('../flutter_app/pubspec.yaml').readAsStringSync();
    final appVersion = RegExp(
      r'^version: (\d+\.\d+\.\d+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(cliVersion, appVersion);
  });
}
