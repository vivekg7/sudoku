import 'dart:convert';
import 'dart:io';

import 'package:cli/src/storage.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

const _givens =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

Puzzle _puzzle([String givens = _givens]) {
  final board = Board.fromString(givens);
  return Puzzle(
    initialBoard: board,
    solution: board.clone(),
    board: board.clone(),
    difficulty: Difficulty.hard,
  );
}

void main() {
  group('resolveDataDir', () {
    test('uses XDG_DATA_HOME on Linux', () {
      expect(
        resolveDataDir(
          environment: {'XDG_DATA_HOME': '/data', 'HOME': '/home/u'},
          operatingSystem: 'linux',
        ),
        '/data/sudoku',
      );
    });

    test('falls back to ~/.local/share on Linux', () {
      expect(
        resolveDataDir(
          environment: {'HOME': '/home/u'},
          operatingSystem: 'linux',
        ),
        '/home/u/.local/share/sudoku',
      );
    });

    test('ignores an empty or relative XDG_DATA_HOME', () {
      for (final xdg in ['', 'relative/dir']) {
        expect(
          resolveDataDir(
            environment: {'XDG_DATA_HOME': xdg, 'HOME': '/home/u'},
            operatingSystem: 'linux',
          ),
          '/home/u/.local/share/sudoku',
        );
      }
    });

    test('uses Application Support on macOS', () {
      expect(
        resolveDataDir(
          environment: {'HOME': '/Users/u', 'XDG_DATA_HOME': '/ignored'},
          operatingSystem: 'macos',
        ),
        '/Users/u/Library/Application Support/sudoku',
      );
    });

    test('uses APPDATA on Windows, then USERPROFILE', () {
      expect(
        resolveDataDir(
          environment: {r'APPDATA': r'C:\Users\u\AppData\Roaming'},
          operatingSystem: 'windows',
        ),
        r'C:\Users\u\AppData\Roaming\sudoku',
      );
      expect(
        resolveDataDir(
          environment: {'USERPROFILE': r'C:\Users\u'},
          operatingSystem: 'windows',
        ),
        r'C:\Users\u\AppData\Roaming\sudoku',
      );
    });

    test('explains a missing HOME', () {
      expect(
        () => resolveDataDir(environment: {}, operatingSystem: 'linux'),
        throwsA(
          isA<StorageException>().having(
            (e) => e.message,
            'message',
            contains(r'$HOME'),
          ),
        ),
      );
    });
  });

  group('Storage', () {
    late Directory dir;
    late Storage storage;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('sudoku_cli_test');
      storage = Storage.inDataDir('${dir.path}/data');
    });

    tearDown(() => dir.deleteSync(recursive: true));

    test('places files in the data directory, or the save where asked', () {
      expect(storage.savePath, '${dir.path}/data/save.json');
      expect(storage.statsPath, '${dir.path}/data/stats.json');
      final custom = Storage.inDataDir(
        '${dir.path}/data',
        savePath: '${dir.path}/mine.json',
      );
      expect(custom.savePath, '${dir.path}/mine.json');
      expect(custom.statsPath, '${dir.path}/data/stats.json');
    });

    test('round-trips a save with its hint and mistake counts', () {
      expect(storage.readSave(), isNull);
      storage.writeSave(
        _puzzle(),
        elapsedSeconds: 754,
        hintsByLevel: {HintLevel.nudge: 2},
        hintsByStrategy: {StrategyType.nakedSingle: 2},
        mistakeCount: 3,
      );
      final saved = storage.readSave()!;
      expect(saved.puzzle.initialBoard.toFlatString(), _givens);
      expect(saved.entry.elapsedSeconds, 754);
      expect(saved.entry.hintsByLevel, {HintLevel.nudge: 2});
      expect(saved.entry.mistakeCount, 3);
      expect(saved.summary, 'Hard, 12:34 played');
      expect(saved.isSamePuzzle(_puzzle()), isTrue);
      expect(
        saved.isSamePuzzle(_puzzle(_givens.replaceFirst('5', '0'))),
        isFalse,
      );
      expect(File('${storage.savePath}.tmp').existsSync(), isFalse);

      storage.deleteSave();
      expect(storage.hasSave, isFalse);
    });

    test('reports a damaged save instead of crashing', () {
      File(storage.savePath)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{"puzzle": ');
      expect(storage.readSave, throwsA(isA<StorageException>()));
      File(storage.savePath).writeAsStringSync('[1, 2]');
      expect(storage.readSave, throwsA(isA<StorageException>()));
      File(storage.savePath).writeAsStringSync('{"id": 1}');
      expect(storage.readSave, throwsA(isA<StorageException>()));
    });

    test('records stats and refuses to overwrite a damaged stats file', () {
      final stats = GameStats(
        id: '1',
        difficulty: Difficulty.easy,
        solveTimeSeconds: 60,
        completed: true,
        playedAt: DateTime(2026),
      );
      storage.recordStats(stats);
      storage.recordStats(stats);
      expect(storage.readStats().all.totalGames, 2);

      File(storage.statsPath).writeAsStringSync('not json');
      expect(
        () => storage.recordStats(stats),
        throwsA(isA<StorageException>()),
      );
      expect(File(storage.statsPath).readAsStringSync(), 'not json');
    });

    group('migrateLegacyFiles', () {
      late Directory cwd;

      setUp(() => cwd = Directory('${dir.path}/cwd')..createSync());

      test('moves old files from the working directory and says so', () {
        File('${cwd.path}/$legacySaveFileName').writeAsStringSync('save');
        File('${cwd.path}/$legacyStatsFileName').writeAsStringSync('stats');

        final messages = storage.migrateLegacyFiles(cwd.path);

        expect(messages, hasLength(2));
        expect(messages.first, startsWith('Moved your saved game'));
        expect(File(storage.savePath).readAsStringSync(), 'save');
        expect(File(storage.statsPath).readAsStringSync(), 'stats');
        expect(cwd.listSync(), isEmpty);
      });

      test('keeps existing data and leaves the old file alone', () {
        File(storage.savePath)
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('new');
        File('${cwd.path}/$legacySaveFileName').writeAsStringSync('old');

        final messages = storage.migrateLegacyFiles(cwd.path);

        expect(messages.single, contains('kept the one in'));
        expect(File(storage.savePath).readAsStringSync(), 'new');
        expect(
          File('${cwd.path}/$legacySaveFileName').readAsStringSync(),
          'old',
        );
      });

      test('does nothing when there is nothing to migrate', () {
        expect(storage.migrateLegacyFiles(cwd.path), isEmpty);
      });
    });
  });

  test('writeFileAtomically replaces the whole file', () {
    final dir = Directory.systemTemp.createTempSync('sudoku_cli_atomic');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/nested/file.json';
    writeFileAtomically(path, jsonEncode({'a': 1}));
    writeFileAtomically(path, jsonEncode({'b': 2}));
    expect(jsonDecode(File(path).readAsStringSync()), {'b': 2});
    expect(Directory('${dir.path}/nested').listSync(), hasLength(1));
  });
}
