import 'package:sudoku_core/sudoku_core.dart';

import 'storage.dart';

/// The post-game analysis as plain text lines.
List<String> analysisLines(PuzzleAnalysis analysis) {
  final sb = analysis.scoreBreakdown;
  return [
    '--- Puzzle Analysis ---',
    'Difficulty: ${analysis.difficulty.label} (score: ${sb.totalScore})',
    'Hardest strategy: ${analysis.hardestStrategy.label}',
    'Total steps: ${analysis.steps.length}',
    '',
    'Strategies used:',
    for (final sc in analysis.strategyCounts)
      '  ${sc.strategy.label}: ${sc.count}x',
    if (analysis.bottlenecks.isNotEmpty) ...[
      '',
      'Bottleneck cells:',
      for (final b in analysis.bottlenecks)
        '  R${b.row + 1}C${b.col + 1} = ${b.value} (${b.strategy.label})',
    ],
    '',
    'Score breakdown:',
    '  Level floor (${analysis.difficulty.label}): '
        '${sb.hardestContribution}',
    '  Advanced techniques: ${sb.advancedTotal} /4 = '
        '${sb.advancedContribution}',
    '  Given penalty (${sb.givenCount} givens): ${sb.givenPenalty}',
    '  Step penalty (${sb.stepCount} steps): ${sb.stepPenalty}',
    if (sb.levelCap > 0)
      '  Level cap (${analysis.difficulty.label} max): -${sb.levelCap}',
    '  Total: ${sb.totalScore}',
  ];
}

/// Accumulated stats as plain text lines.
List<String> statsLines(StatsStore stats) {
  final store = stats.all;
  if (store.totalGames == 0) return ['No stats recorded yet.'];
  return [
    '--- Accumulated Stats ---',
    'Games played: ${store.totalGames}',
    'Solved: ${store.completedGames}',
    if (store.analyzedGames > 0) 'Analyzed: ${store.analyzedGames}',
    if (store.abandonedGames > 0) 'Abandoned: ${store.abandonedGames}',
    'Completion rate: ${(store.completionRate * 100).toStringAsFixed(1)}%',
    if (store.completedGames > 0) ...[
      'Average solve time: ${formatSeconds(store.averageSolveTime.round())}',
      'Best solve time: ${formatSeconds(store.bestSolveTime!)}',
    ],
    'Current streak: ${store.currentStreak}',
    'Longest streak: ${store.longestStreak}',
    if (store.gamesByDifficulty.isNotEmpty) ...[
      'Games by difficulty:',
      for (final e in store.gamesByDifficulty.entries)
        '  ${e.key.label}: ${e.value}',
    ],
    if (store.totalHintsByLevel.isNotEmpty) ...[
      'Total hints:',
      for (final e in store.totalHintsByLevel.entries)
        '  ${e.key.name}: ${e.value}',
    ],
  ];
}
