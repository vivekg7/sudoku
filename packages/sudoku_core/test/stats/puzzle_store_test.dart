import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

// A solved board string for testing.
const _solvedFlat =
    '534678912'
    '672195348'
    '198342567'
    '859761423'
    '426853791'
    '713924856'
    '961537284'
    '287419635'
    '345286179';

// A partial board (with some cells empty).
const _partialFlat =
    '530070000'
    '600195000'
    '098000060'
    '800060003'
    '400803001'
    '700020006'
    '060000280'
    '000419005'
    '000080079';

Puzzle _makePuzzle() {
  final initial = Board.fromString(_partialFlat);
  final solution = Board.fromString(_solvedFlat);
  final board = initial.clone();
  return Puzzle(
    initialBoard: initial,
    solution: solution,
    board: board,
    difficulty: Difficulty.beginner,
  );
}

void main() {
  group('PuzzleEntry', () {
    test('JSON round-trip preserves all fields', () {
      final entry = PuzzleEntry(
        id: 'p-1',
        puzzle: _makePuzzle(),
        bookmarked: true,
        savedAt: DateTime(2026, 3, 14),
      );

      final json = entry.toJson();
      final restored = PuzzleEntry.fromJson(json);

      expect(restored.id, 'p-1');
      expect(restored.bookmarked, isTrue);
      expect(restored.savedAt, DateTime(2026, 3, 14));
      expect(restored.puzzle.difficulty, Difficulty.beginner);
      expect(
        restored.puzzle.initialBoard.toFlatString(),
        entry.puzzle.initialBoard.toFlatString(),
      );
      expect(
        restored.puzzle.solution.toFlatString(),
        entry.puzzle.solution.toFlatString(),
      );
    });

    test('round-trip keeps bookmark, candidates, quote and progress', () {
      final puzzle = Puzzle(
        initialBoard: Board.fromString(_partialFlat),
        solution: Board.fromString(_solvedFlat),
        board: Board.fromString(_partialFlat),
        difficulty: Difficulty.hard,
        quoteId: 42,
        createdAt: DateTime(2026, 3, 1, 8),
      );
      puzzle.board.getCell(0, 2).setValue(4); // user entry
      puzzle.board.getCell(0, 3).setCandidates(CandidateSet.of([2, 6]));

      final entry = PuzzleEntry(
        id: 'p-full',
        puzzle: puzzle,
        bookmarked: true,
        elapsedSeconds: 321,
        hintsByLevel: {HintLevel.nudge: 2},
        hintsByStrategy: {StrategyType.xWing: 1},
        mistakeCount: 3,
        savedAt: DateTime(2026, 3, 14, 23, 30),
      );
      final json = entry.toJson();
      expect(json['savedAt'], endsWith('Z'));
      expect(json['createdAt'], endsWith('Z'));

      final restored = PuzzleEntry.fromJson(json);
      final board = restored.puzzle.board;

      expect(restored.bookmarked, isTrue);
      expect(restored.elapsedSeconds, 321);
      expect(restored.hintsByLevel, {HintLevel.nudge: 2});
      expect(restored.hintsByStrategy, {StrategyType.xWing: 1});
      expect(restored.mistakeCount, 3);
      expect(restored.savedAt, DateTime(2026, 3, 14, 23, 30));
      expect(restored.puzzle.createdAt, DateTime(2026, 3, 1, 8));
      expect(restored.puzzle.quoteId, 42);
      expect(restored.puzzle.difficulty, Difficulty.hard);
      // Given/user split: givens stay locked, user entries stay editable.
      expect(board.getCell(0, 0).isGiven, isTrue);
      expect(board.getCell(0, 0).value, 5);
      expect(board.getCell(0, 2).isGiven, isFalse);
      expect(board.getCell(0, 2).value, 4);
      expect(board.getCell(0, 3).candidates.toSet(), {2, 6});
    });

    test('round-trip keeps color marks and the practice strategy', () {
      final colors = List.filled(81, 0)
        ..[0] = 3
        ..[80] = Puzzle.colorCount;
      final puzzle = Puzzle(
        initialBoard: Board.fromString(_partialFlat),
        solution: Board.fromString(_solvedFlat),
        board: Board.fromString(_partialFlat),
        difficulty: Difficulty.medium,
        cellColors: colors,
        practiceStrategy: StrategyType.xWing,
      );
      final restored = PuzzleEntry.fromJson(
        PuzzleEntry(id: 'c', puzzle: puzzle).toJson(),
      );
      expect(restored.puzzle.cellColors, colors);
      expect(restored.puzzle.practiceStrategy, StrategyType.xWing);
    });

    test('writes no color or practice fields for a plain puzzle', () {
      final json = PuzzleEntry(id: 'p', puzzle: _makePuzzle()).toJson();
      expect(json.containsKey('cellColors'), isFalse);
      expect(json.containsKey('practiceStrategy'), isFalse);
    });

    test('drops malformed color marks and unknown strategies', () {
      final json = PuzzleEntry(id: 'p', puzzle: _makePuzzle()).toJson();
      for (final bad in [
        [1, 2, 3],
        List.filled(81, Puzzle.colorCount + 1),
        List.filled(81, 'red'),
      ]) {
        final restored = PuzzleEntry.fromJson({
          ...json,
          'cellColors': bad,
          'practiceStrategy': 'superFish',
        });
        expect(restored.puzzle.hasColors, isFalse);
        expect(restored.puzzle.practiceStrategy, isNull);
      }
    });

    test('reads legacy entries with local timestamps', () {
      final json = PuzzleEntry(id: 'old', puzzle: _makePuzzle()).toJson()
        ..['savedAt'] = '2026-03-14T09:30:00.000'
        ..['createdAt'] = '2026-03-13T09:30:00.000';
      final restored = PuzzleEntry.fromJson(json);
      expect(restored.savedAt, DateTime(2026, 3, 14, 9, 30));
      expect(restored.puzzle.createdAt, DateTime(2026, 3, 13, 9, 30));
    });

    test('unknown hint enums are dropped, not fatal', () {
      final json = PuzzleEntry(id: 'p', puzzle: _makePuzzle()).toJson()
        ..['hintsByLevel'] = {'nudge': 1, 'oracle': 5}
        ..['hintsByStrategy'] = {'futureWing': 2};
      final restored = PuzzleEntry.fromJson(json);
      expect(restored.hintsByLevel, {HintLevel.nudge: 1});
      expect(restored.hintsByStrategy, isEmpty);
    });

    test('malformed entries throw RecordFormatException', () {
      final json = PuzzleEntry(id: 'p', puzzle: _makePuzzle()).toJson();
      for (final bad in [
        {...json, 'difficulty': 'grandmaster'},
        {...json, 'initialBoard': '123'},
        {...json, 'currentBoard': 'x' * 81},
        {...json}..remove('id'),
      ]) {
        expect(
          () => PuzzleEntry.fromJson(bad),
          throwsA(isA<RecordFormatException>()),
        );
      }
    });

    test('hasProgress is false only for an untouched puzzle', () {
      expect(PuzzleEntry(id: 'p', puzzle: _makePuzzle()).hasProgress, isFalse);
      expect(
        PuzzleEntry(
          id: 'p',
          puzzle: _makePuzzle(),
          elapsedSeconds: 5,
        ).hasProgress,
        isTrue,
      );
      final played = _makePuzzle()..board.getCell(0, 2).setValue(4);
      expect(PuzzleEntry(id: 'p', puzzle: played).hasProgress, isTrue);
    });

    test('round-trip preserves current board state', () {
      final puzzle = _makePuzzle();
      // Simulate player filling in a cell.
      puzzle.board.getCell(0, 2).setValue(4);

      final entry = PuzzleEntry(id: 'p-2', puzzle: puzzle);
      final json = entry.toJson();
      final restored = PuzzleEntry.fromJson(json);

      expect(restored.puzzle.board.getCell(0, 2).value, 4);
    });

    test('round-trip preserves given status', () {
      final entry = PuzzleEntry(id: 'p-3', puzzle: _makePuzzle());
      final json = entry.toJson();
      final restored = PuzzleEntry.fromJson(json);

      // Cell (0,0) has value 5 in initial board - should be a given.
      expect(restored.puzzle.initialBoard.getCell(0, 0).isGiven, isTrue);
      // Cell (0,2) is empty in initial board - should not be a given.
      expect(restored.puzzle.initialBoard.getCell(0, 2).isGiven, isFalse);
    });
  });

  group('PuzzleStore', () {
    late PuzzleStore store;

    setUp(() {
      store = PuzzleStore();
    });

    test('starts empty', () {
      expect(store.entries, isEmpty);
    });

    test('save and load', () {
      final entry = PuzzleEntry(id: 'p-1', puzzle: _makePuzzle());
      store.save(entry);

      expect(store.entries.length, 1);
      expect(store.load('p-1'), isNotNull);
      expect(store.load('p-1')!.id, 'p-1');
    });

    test('remove', () {
      store.save(PuzzleEntry(id: 'p-1', puzzle: _makePuzzle()));
      store.remove('p-1');

      expect(store.entries, isEmpty);
      expect(store.load('p-1'), isNull);
    });

    test('toggleBookmark', () {
      store.save(PuzzleEntry(id: 'p-1', puzzle: _makePuzzle()));

      expect(store.load('p-1')!.bookmarked, isFalse);

      store.toggleBookmark('p-1');
      expect(store.load('p-1')!.bookmarked, isTrue);

      store.toggleBookmark('p-1');
      expect(store.load('p-1')!.bookmarked, isFalse);
    });

    test('inProgress filters unsolved, non-bookmarked', () {
      store.save(PuzzleEntry(id: 'p-1', puzzle: _makePuzzle()));
      store.save(
        PuzzleEntry(id: 'p-2', puzzle: _makePuzzle(), bookmarked: true),
      );

      expect(store.inProgress.length, 1);
      expect(store.inProgress.first.id, 'p-1');
    });

    test('bookmarked filters bookmarked puzzles', () {
      store.save(PuzzleEntry(id: 'p-1', puzzle: _makePuzzle()));
      store.save(
        PuzzleEntry(id: 'p-2', puzzle: _makePuzzle(), bookmarked: true),
      );

      expect(store.bookmarked.length, 1);
      expect(store.bookmarked.first.id, 'p-2');
    });

    test('JSON round-trip preserves all entries', () {
      store.save(PuzzleEntry(id: 'p-1', puzzle: _makePuzzle()));
      store.save(
        PuzzleEntry(id: 'p-2', puzzle: _makePuzzle(), bookmarked: true),
      );

      final json = store.toJson();
      final restored = PuzzleStore.fromJson(json);

      expect(restored.entries.length, 2);
      expect(restored.load('p-2')!.bookmarked, isTrue);
    });

    test('toJson writes a version', () {
      expect(store.toJson()['version'], PuzzleStore.schemaVersion);
    });

    test('one bad entry keeps the rest', () {
      final good = PuzzleEntry(id: 'good', puzzle: _makePuzzle()).toJson();
      final restored = PuzzleStore.fromJson({
        'entries': [
          {...good, 'id': 'bad', 'difficulty': 'grandmaster'},
          42,
          good,
        ],
      });
      expect(restored.entries.map((e) => e.id), ['good']);
      expect(restored.skippedRecords, 2);
    });
  });

  group('PuzzleStore bookmarks and saves', () {
    late PuzzleStore store;

    setUp(() => store = PuzzleStore());

    PuzzleEntry entry(
      String id, {
      bool bookmarked = false,
      DateTime? savedAt,
      Puzzle? puzzle,
    }) => PuzzleEntry(
      id: id,
      puzzle: puzzle ?? _makePuzzle(),
      bookmarked: bookmarked,
      savedAt: savedAt,
    );

    test('saveProgress keeps an existing bookmark', () {
      store.save(entry('p', bookmarked: true));
      // A game screen saving progress does not know about bookmarks.
      store.saveProgress(entry('p', bookmarked: false));
      expect(store.load('p')!.bookmarked, isTrue);
    });

    test('saveProgress stores a snapshot, not the live puzzle', () {
      final live = _makePuzzle();
      store.saveProgress(entry('p', puzzle: live));
      live.board.getCell(0, 2).setValue(4);

      expect(store.load('p')!.puzzle.board.getCell(0, 2).value, 0);
    });

    test('detached copies do not write through to the store', () {
      store.save(entry('p'));
      final playing = store.load('p')!.detached();
      playing.puzzle.board.getCell(0, 2).setValue(4);

      expect(store.load('p')!.puzzle.board.getCell(0, 2).value, 0);
    });

    test('finish removes plain saves', () {
      store.save(entry('p'));
      store.finish('p');
      expect(store.load('p'), isNull);
    });

    test('finish resets bookmarked entries for replay', () {
      final played = _makePuzzle()..board.getCell(0, 2).setValue(4);
      store.save(
        PuzzleEntry(
          id: 'b',
          puzzle: played,
          bookmarked: true,
          elapsedSeconds: 90,
          hintsByLevel: {HintLevel.nudge: 1},
          mistakeCount: 2,
        ),
      );

      store.finish('b');

      final kept = store.load('b')!;
      expect(kept.bookmarked, isTrue);
      expect(kept.hasProgress, isFalse);
      expect(kept.elapsedSeconds, 0);
      expect(kept.mistakeCount, 0);
      expect(kept.hintsByLevel, isEmpty);
      expect(
        kept.puzzle.board.toFlatString(),
        kept.puzzle.initialBoard.toFlatString(),
      );
      expect(kept.puzzle.completionType, isNull);
    });

    test('finish on an unknown id does nothing', () {
      store.finish('nope');
      expect(store.entries, isEmpty);
    });

    test('in-progress saves are capped, dropping the oldest', () {
      final base = DateTime(2026);
      for (var i = 0; i < PuzzleStore.maxInProgress + 5; i++) {
        store.saveProgress(
          entry('p$i', savedAt: base.add(Duration(minutes: i))),
        );
      }
      store.save(entry('b', bookmarked: true, savedAt: base));
      store.saveProgress(entry('last', savedAt: base.add(Duration(days: 1))));

      expect(store.inProgress, hasLength(PuzzleStore.maxInProgress));
      expect(store.load('p0'), isNull);
      expect(store.load('last'), isNotNull);
      // Bookmarks are never dropped to make room for saves.
      expect(store.load('b'), isNotNull);
    });

    test('bookmarks are refused at the cap', () {
      for (var i = 0; i < PuzzleStore.maxBookmarks; i++) {
        store.save(entry('b$i', bookmarked: true));
      }
      store.save(entry('p'));

      expect(store.canAddBookmark, isFalse);
      expect(store.toggleBookmark('p'), isFalse);
      expect(store.load('p')!.bookmarked, isFalse);
      // Removing a bookmark is always allowed.
      expect(store.toggleBookmark('b0'), isTrue);
      expect(store.toggleBookmark('p'), isTrue);
    });

    test('merge keeps the newer entry on an id clash', () {
      store.save(entry('a', savedAt: DateTime(2026, 1)));
      store.save(entry('b', savedAt: DateTime(2026, 5)));
      final other = PuzzleStore()
        ..save(entry('a', bookmarked: true, savedAt: DateTime(2026, 2)))
        ..save(entry('b', bookmarked: true, savedAt: DateTime(2026, 4)))
        ..save(entry('c', savedAt: DateTime(2026, 3)));

      expect(store.merge(other), 2);
      expect(store.load('a')!.bookmarked, isTrue);
      expect(store.load('b')!.bookmarked, isFalse);
      expect(store.load('c'), isNotNull);
    });

    test('merge applies the limits', () {
      final other = PuzzleStore();
      for (var i = 0; i < PuzzleStore.maxBookmarks + 3; i++) {
        other.save(
          entry(
            'b$i',
            bookmarked: true,
            savedAt: DateTime(2026).add(Duration(minutes: i)),
          ),
        );
      }
      store.merge(other);
      expect(store.bookmarked, hasLength(PuzzleStore.maxBookmarks));
      expect(store.load('b0'), isNull);
    });
  });
}
