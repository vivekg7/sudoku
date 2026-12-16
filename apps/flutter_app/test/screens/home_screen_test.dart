import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/game_screen.dart';
import 'package:sudoku/screens/home_screen.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/services/training_storage_service.dart';
import 'package:sudoku/theme/app_theme.dart';
import 'package:sudoku/widgets/number_pad.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../helpers/fixtures.dart';
import '../helpers/services.dart';

void main() {
  usePathProviderSandbox();

  Future<StorageService> pumpHome(WidgetTester tester, {Size? size}) async {
    final (storage, settings) = await initServices(tester);
    settings.setAnimationsEnabled(false);
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Colors.blue, Brightness.light),
        home: HomeScreen(
          storage: storage,
          settings: settings,
          trainingStorage: TrainingStorageService(),
        ),
      ),
    );
    return storage;
  }

  testWidgets('no Continue button without a saved game', (tester) async {
    await pumpHome(tester);
    expect(find.text('Continue'), findsNothing);
  });

  testWidgets('Continue resumes the most recent in-progress game', (
    tester,
  ) async {
    final storage = await pumpHome(tester);
    final older = PuzzleEntry(
      id: 'older',
      puzzle: testPuzzle(),
      elapsedSeconds: 30,
      savedAt: DateTime(2026, 1, 1),
    );
    final latest = PuzzleEntry(
      id: 'latest',
      puzzle: testPuzzle(),
      elapsedSeconds: 125,
      savedAt: DateTime(2026, 6, 1),
    );
    await tester.runAsync(() async {
      await storage.savePuzzle(older);
      await storage.savePuzzle(latest);
    });
    await tester.pump();

    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Beginner · 02:05'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(GameScreen), findsOneWidget);
    final state = tester.widget<NumberPad>(find.byType(NumberPad)).gameState;
    // A detached copy of the stored puzzle, not the stored object itself.
    expect(state.puzzle, isNot(same(latest.puzzle)));
    expect(
      state.puzzle!.board.toFlatString(),
      latest.puzzle.board.toFlatString(),
    );
    expect(state.elapsedSeconds, 125);
  });

  testWidgets('fits a short landscape window', (tester) async {
    await pumpHome(tester, size: const Size(1000, 480));
    expect(tester.takeException(), isNull);
    final easy = tester.getCenter(find.text(Difficulty.beginner.label));
    final settings = tester.getCenter(find.text('Settings'));
    expect(settings.dx, greaterThan(easy.dx), reason: 'nav sits beside');
  });
}
