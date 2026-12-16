import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku_core/sudoku_core.dart';

const _solvedFlat =
    '534678912672195348198342567859761423426853791713924856961537284287419635345286179';
const _partialFlat =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

Puzzle _puzzle() => Puzzle(
  initialBoard: Board.fromString(_partialFlat),
  solution: Board.fromString(_solvedFlat),
  board: Board.fromString(_partialFlat),
  difficulty: Difficulty.easy,
);

GameStats _game(String id, {CompletionType type = CompletionType.solved}) =>
    GameStats(
      id: id,
      difficulty: Difficulty.easy,
      solveTimeSeconds: 60,
      completed: type == CompletionType.solved,
      completionType: type,
      playedAt: DateTime(2026, 1, 1),
    );

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('storage_service_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<StorageService> open() async {
    final service = StorageService();
    await service.init(directory: dir);
    return service;
  }

  File file(String name) => File('${dir.path}/$name');

  test('starts empty when no files exist', () async {
    final storage = await open();
    expect(storage.stats.games, isEmpty);
    expect(storage.puzzles.entries, isEmpty);
    expect(storage.quarantinedFiles, isEmpty);
  });

  test('data survives a restart', () async {
    final storage = await open();
    await storage.recordGame(_game('g1'));
    await storage.savePuzzle(PuzzleEntry(id: 'p1', puzzle: _puzzle()));
    await storage.flush();

    final reopened = await open();
    expect(reopened.stats.games.single.id, 'g1');
    expect(reopened.puzzles.load('p1'), isNotNull);
  });

  test('a corrupt stats file is set aside, not wiped', () async {
    file(StorageService.statsFileName).writeAsStringSync('{"games": [');
    final first = await open();
    expect(first.stats.games, isEmpty);
    expect(first.quarantinedFiles, hasLength(1));

    final storage = await open();
    // The first open moved the bad file; this one starts clean.
    expect(storage.stats.games, isEmpty);
    final names = dir.listSync().map((e) => e.uri.pathSegments.last);
    expect(
      names.where((n) => n.startsWith('sudoku_stats.json.corrupt-')),
      hasLength(1),
    );
  });

  test('quarantined files are reported for the startup notice', () async {
    file(StorageService.puzzlesFileName).writeAsStringSync('garbage');
    final storage = await open();

    expect(storage.quarantinedFiles, hasLength(1));
    expect(storage.quarantinedFiles.single, contains('sudoku_puzzles.json'));
    // Saving afterwards does not touch the set-aside copy.
    await storage.savePuzzle(PuzzleEntry(id: 'p', puzzle: _puzzle()));
    await storage.flush();
    expect(File(storage.quarantinedFiles.single).readAsStringSync(), 'garbage');
  });

  test('a partly readable file keeps good records and a copy', () async {
    final good = _game('good').toJson();
    file(StorageService.statsFileName).writeAsStringSync(
      jsonEncode({
        'games': [
          good,
          {...good, 'id': 'bad', 'difficulty': 'grandmaster'},
        ],
      }),
    );

    final storage = await open();
    expect(storage.stats.games.map((g) => g.id), ['good']);
    expect(storage.quarantinedFiles, hasLength(1));
    expect(
      File(storage.quarantinedFiles.single).readAsStringSync(),
      contains('grandmaster'),
    );
  });

  group('saved puzzles', () {
    test('saving progress keeps the bookmark', () async {
      final storage = await open();
      await storage.savePuzzle(PuzzleEntry(id: 'p', puzzle: _puzzle()));
      await storage.toggleBookmark('p');

      // The game screen re-saves without knowing about the bookmark.
      await storage.savePuzzle(PuzzleEntry(id: 'p', puzzle: _puzzle()));
      expect(storage.puzzles.load('p')!.bookmarked, isTrue);
    });

    test('finishing removes plain saves and resets bookmarks', () async {
      final storage = await open();
      final played = _puzzle()..board.getCell(0, 2).setValue(4);
      await storage.savePuzzle(PuzzleEntry(id: 'plain', puzzle: played));
      await storage.savePuzzle(
        PuzzleEntry(id: 'marked', puzzle: played, elapsedSeconds: 30),
      );
      await storage.toggleBookmark('marked');

      await storage.finishPuzzle('plain');
      await storage.finishPuzzle('marked');

      expect(storage.puzzles.load('plain'), isNull);
      final marked = storage.puzzles.load('marked')!;
      expect(marked.bookmarked, isTrue);
      expect(marked.hasProgress, isFalse);
    });

    test('deleting with abandoned stats records the game', () async {
      final storage = await open();
      await storage.savePuzzle(PuzzleEntry(id: 'p', puzzle: _puzzle()));

      await storage.removePuzzle(
        'p',
        abandoned: _game('a', type: CompletionType.abandoned),
      );
      await storage.flush();

      final reopened = await open();
      expect(reopened.puzzles.load('p'), isNull);
      expect(reopened.stats.all.abandonedGames, 1);
    });

    test('bookmark limit is reported', () async {
      final storage = await open();
      for (var i = 0; i < PuzzleStore.maxBookmarks; i++) {
        storage.puzzles.save(
          PuzzleEntry(id: 'b$i', puzzle: _puzzle(), bookmarked: true),
        );
      }
      await storage.savePuzzle(PuzzleEntry(id: 'p', puzzle: _puzzle()));

      expect(await storage.toggleBookmark('p'), isFalse);
    });

    test('an oversized legacy file is trimmed on load', () async {
      final entries = [
        for (var i = 0; i < PuzzleStore.maxInProgress + 10; i++)
          PuzzleEntry(
            id: 'p$i',
            puzzle: _puzzle(),
            savedAt: DateTime(2026).add(Duration(minutes: i)),
          ).toJson(),
      ];
      file(StorageService.puzzlesFileName)
          .writeAsStringSync(jsonEncode({'entries': entries}));

      final storage = await open();
      expect(storage.puzzles.inProgress, hasLength(PuzzleStore.maxInProgress));
      expect(storage.puzzles.load('p0'), isNull);
    });
  });
}
