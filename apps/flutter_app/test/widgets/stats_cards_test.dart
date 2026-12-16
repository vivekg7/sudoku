import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/widgets/stats/stats_tab_body.dart';
import 'package:sudoku_core/sudoku_core.dart';

GameStats _game(String id, CompletionType type, Difficulty difficulty) =>
    GameStats(
      id: id,
      difficulty: difficulty,
      solveTimeSeconds: 120,
      completed: type == CompletionType.solved,
      completionType: type,
      playedAt: DateTime(2026, 1, int.parse(id)),
    );

String _valueOf(WidgetTester tester, String label) {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
  final texts = tester
      .widgetList<Text>(
        find.descendant(of: row.first, matching: find.byType(Text)),
      )
      .map((t) => t.data)
      .toList();
  return texts.last!;
}

void main() {
  testWidgets('overview and streaks reflect how games ended', (tester) async {
    final store = StatsStore()
      ..record(_game('1', CompletionType.solved, Difficulty.easy))
      ..record(_game('2', CompletionType.solved, Difficulty.easy))
      ..record(_game('3', CompletionType.analyzed, Difficulty.hard))
      ..record(_game('4', CompletionType.solved, Difficulty.easy))
      ..record(_game('5', CompletionType.abandoned, Difficulty.easy));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StatsTabBody(store: store)),
      ),
    );

    expect(_valueOf(tester, 'Games played'), '5');
    expect(_valueOf(tester, 'Solved'), '3');
    expect(_valueOf(tester, 'Analyzed'), '1');
    expect(_valueOf(tester, 'Abandoned'), '1');
    expect(_valueOf(tester, 'Solve rate'), '60%');

    await tester.scrollUntilVisible(find.text('Longest streak'), 100);
    expect(_valueOf(tester, 'Current streak'), '0');
    expect(_valueOf(tester, 'Longest streak'), '2');
  });

  testWidgets('a difficulty tab only counts its games', (tester) async {
    final store = StatsStore()
      ..record(_game('1', CompletionType.solved, Difficulty.easy))
      ..record(_game('2', CompletionType.analyzed, Difficulty.hard));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatsTabBody(store: store, difficulty: Difficulty.hard),
        ),
      ),
    );

    expect(_valueOf(tester, 'Games played'), '1');
    expect(_valueOf(tester, 'Solved'), '0');
    expect(_valueOf(tester, 'Analyzed'), '1');
  });
}
