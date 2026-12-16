import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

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

void main() {
  group('DataExport', () {
    test('full round-trip: stats + puzzles', () {
      final stats = StatsStore();
      stats.record(
        GameStats(
          id: 'g-1',
          difficulty: Difficulty.medium,
          solveTimeSeconds: 250,
          completed: true,
          hintsByLevel: {HintLevel.nudge: 1},
          playedAt: DateTime(2026, 3, 14),
        ),
      );

      final puzzles = PuzzleStore();
      puzzles.save(
        PuzzleEntry(
          id: 'p-1',
          puzzle: Puzzle(
            initialBoard: Board.fromString(_partialFlat),
            solution: Board.fromString(_solvedFlat),
            board: Board.fromString(_partialFlat),
            difficulty: Difficulty.beginner,
          ),
          bookmarked: true,
        ),
      );

      final export = DataExport(stats: stats, puzzles: puzzles);
      final jsonString = export.toJsonString();

      expect(jsonString, contains('"version": ${DataExport.currentVersion}'));

      // Round-trip.
      final restored = DataExport.fromJsonString(jsonString);

      expect(restored.version, DataExport.currentVersion);
      expect(restored.skippedRecords, 0);
      expect(restored.stats.games, hasLength(1));
      expect(restored.stats.games.first.id, 'g-1');
      expect(restored.stats.games.first.difficulty, Difficulty.medium);

      expect(restored.puzzles.entries.length, 1);
      expect(restored.puzzles.load('p-1')!.bookmarked, isTrue);
    });

    test('empty data round-trips', () {
      final export = DataExport(stats: StatsStore(), puzzles: PuzzleStore());
      final jsonString = export.toJsonString();
      final restored = DataExport.fromJsonString(jsonString);

      expect(restored.stats.games, isEmpty);
      expect(restored.puzzles.entries, isEmpty);
      expect(restored.settings, isNull);
      expect(restored.training, isNull);
    });

    test('settings and training travel as opaque maps', () {
      final export = DataExport(
        stats: StatsStore(),
        puzzles: PuzzleStore(),
        settings: {'themeMode': 'dark'},
        training: {
          'numberRush_chill': [
            {'streak': 3},
          ],
        },
      );
      final restored = DataExport.fromJsonString(export.toJsonString());

      expect(restored.settings, {'themeMode': 'dark'});
      expect(restored.training!['numberRush_chill'], isList);
    });

    test('reads a version 1 export', () {
      const v1 = '''
{
  "version": 1,
  "exportedAt": "2026-03-14T10:00:00.000",
  "stats": {"games": [{
    "id": "g", "difficulty": "easy", "solveTimeSeconds": 60,
    "completed": true, "hintsByLevel": {}, "hintsByStrategy": {},
    "playedAt": "2026-03-14T09:00:00.000"
  }]},
  "puzzles": {"entries": []}
}''';
      final restored = DataExport.fromJsonString(v1);
      expect(restored.version, 1);
      expect(restored.exportedAt, DateTime(2026, 3, 14, 10));
      expect(restored.stats.games.single.completionType, CompletionType.solved);
    });

    test('rejects an export from a newer app', () {
      final newer =
          '{"version": ${DataExport.currentVersion + 1}, '
          '"stats": {"games": []}, "puzzles": {"entries": []}}';
      expect(
        () => DataExport.fromJsonString(newer),
        throwsA(
          isA<DataImportException>().having(
            (e) => e.message,
            'message',
            contains('newer version'),
          ),
        ),
      );
    });

    test('rejects malformed input with a readable error', () {
      for (final bad in [
        '',
        'not json',
        '[1, 2, 3]',
        '{"hello": "world"}',
        '{"stats": {"games": []}}',
        '{"version": "two", "stats": {}}',
      ]) {
        expect(
          () => DataExport.fromJsonString(bad),
          throwsA(isA<DataImportException>()),
          reason: bad,
        );
      }
    });

    test('skips bad records and counts them', () {
      const text = '''
{"version": 2,
 "stats": {"games": [{"id": "x", "difficulty": "impossible"}]},
 "puzzles": {"entries": [{"id": "p", "difficulty": "easy"}]}}''';
      final restored = DataExport.fromJsonString(text);
      expect(restored.skippedRecords, 2);
    });
  });
}
