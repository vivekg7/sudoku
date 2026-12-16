import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  group('GameStats', () {
    GameStats sample() => GameStats(
      id: 'game-1',
      difficulty: Difficulty.medium,
      solveTimeSeconds: 300,
      completed: true,
      hintsByLevel: {HintLevel.nudge: 2, HintLevel.answer: 1},
      hintsByStrategy: {StrategyType.nakedSingle: 2, StrategyType.xWing: 1},
      playedAt: DateTime(2026, 3, 14),
      puzzleId: 'puzzle-abc',
    );

    test('totalHints sums across levels', () {
      expect(sample().totalHints, 3);
    });

    test('usedHints is true when hints taken', () {
      expect(sample().usedHints, isTrue);
    });

    test('usedHints is false when no hints', () {
      final stats = GameStats(
        id: 'g',
        difficulty: Difficulty.beginner,
        solveTimeSeconds: 60,
        completed: true,
        playedAt: DateTime(2026),
      );
      expect(stats.usedHints, isFalse);
    });

    test('JSON round-trip preserves all fields', () {
      final original = sample();
      final json = original.toJson();
      final restored = GameStats.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.difficulty, original.difficulty);
      expect(restored.solveTimeSeconds, original.solveTimeSeconds);
      expect(restored.completed, original.completed);
      expect(restored.hintsByLevel, original.hintsByLevel);
      expect(restored.hintsByStrategy, original.hintsByStrategy);
      expect(restored.playedAt, original.playedAt);
      expect(restored.puzzleId, original.puzzleId);
    });

    test('round-trip keeps the completion type and writes UTC', () {
      final original = GameStats(
        id: 'a',
        difficulty: Difficulty.hard,
        solveTimeSeconds: 10,
        completed: false,
        completionType: CompletionType.analyzed,
        playedAt: DateTime(2026, 7, 1, 12),
      );
      final json = original.toJson();

      expect(json['completionType'], 'analyzed');
      expect(json['playedAt'], endsWith('Z'));

      final restored = GameStats.fromJson(json);
      expect(restored.completionType, CompletionType.analyzed);
      expect(restored.completed, isFalse);
      expect(restored.playedAt, original.playedAt);
      expect(restored.playedAt.isUtc, isFalse);
    });

    test('completion type defaults from the completed flag', () {
      GameStats make(bool completed) => GameStats(
        id: 'g',
        difficulty: Difficulty.easy,
        solveTimeSeconds: 1,
        completed: completed,
        playedAt: DateTime(2026),
      );
      expect(make(true).completionType, CompletionType.solved);
      expect(make(false).completionType, CompletionType.abandoned);
    });

    test('reads legacy records (local time, no or string type)', () {
      final legacy = {
        'id': 'old',
        'difficulty': 'easy',
        'solveTimeSeconds': 120,
        'completed': true,
        'hintsByLevel': <String, dynamic>{},
        'hintsByStrategy': <String, dynamic>{},
        'playedAt': '2026-03-14T09:30:00.000',
      };
      final solved = GameStats.fromJson(legacy);
      expect(solved.completionType, CompletionType.solved);
      expect(solved.playedAt, DateTime(2026, 3, 14, 9, 30));

      final analyzed = GameStats.fromJson({
        ...legacy,
        'completed': false,
        'completionType': 'analyzed',
      });
      expect(analyzed.completionType, CompletionType.analyzed);

      final quit = GameStats.fromJson({...legacy, 'completed': false});
      expect(quit.completionType, CompletionType.abandoned);
    });

    test('unknown hint levels and strategies are dropped, not fatal', () {
      final json = sample().toJson()
        ..['hintsByLevel'] = {'nudge': 2, 'telepathy': 4}
        ..['hintsByStrategy'] = {'xWing': 1, 'quantumWing': 9}
        ..['completionType'] = 'teleported';
      final restored = GameStats.fromJson(json);

      expect(restored.hintsByLevel, {HintLevel.nudge: 2});
      expect(restored.hintsByStrategy, {StrategyType.xWing: 1});
      // Unknown type falls back to the completed flag.
      expect(restored.completionType, CompletionType.solved);
    });

    test('unusable records throw RecordFormatException', () {
      final json = sample().toJson();
      expect(
        () => GameStats.fromJson({...json, 'difficulty': 'grandmaster'}),
        throwsA(isA<RecordFormatException>()),
      );
      expect(
        () => GameStats.fromJson({...json}..remove('id')),
        throwsA(isA<RecordFormatException>()),
      );
      expect(
        () => GameStats.fromJson({...json, 'playedAt': 'soon'}),
        throwsA(isA<RecordFormatException>()),
      );
    });
  });
}
