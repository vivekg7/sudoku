import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/services/data_transfer_service.dart';
import 'package:sudoku/widgets/import_data_dialog.dart';
import 'package:sudoku_core/sudoku_core.dart';

void main() {
  ImportPreview preview() {
    final stats = StatsStore()
      ..record(
        GameStats(
          id: 'g',
          difficulty: Difficulty.easy,
          solveTimeSeconds: 60,
          completed: true,
          playedAt: DateTime(2026),
        ),
      );
    return ImportPreview(
      DataExport(
        stats: stats,
        puzzles: PuzzleStore(),
        settings: const {'themeMode': 'dark'},
      ),
    );
  }

  Future<ImportMode?> open(WidgetTester tester, {String? tap}) async {
    ImportMode? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showImportDataDialog(context, preview()),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    if (tap != null) {
      await tester.tap(find.text(tap));
      await tester.pumpAndSettle();
    }
    return result;
  }

  testWidgets('shows counts and defaults to merge', (tester) async {
    await open(tester);
    expect(find.text('• 1 finished game'), findsOneWidget);
    expect(find.text('• 0 saved puzzles'), findsOneWidget);
    expect(find.text('• Settings'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Merge'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('returns the chosen mode, or null on cancel', (tester) async {
    ImportMode? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                chosen = await showImportDataDialog(context, preview()),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RadioListTile<ImportMode>, 'Replace'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Replace'));
    await tester.pumpAndSettle();
    expect(chosen, ImportMode.replace);

    expect(await open(tester, tap: 'Cancel'), isNull);
  });

  test('describeImport summarises the result', () {
    expect(
      describeImport((
        gamesAdded: 2,
        puzzlesAdded: 1,
        trainingScores: 0,
        settingsApplied: true,
        backupPath: null,
      ), ImportMode.replace),
      'Imported 2 games, 1 puzzle, settings.',
    );
  });
}
