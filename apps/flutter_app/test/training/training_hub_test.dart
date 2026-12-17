import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/training/training_hub_screen.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/services/training_storage_service.dart';

import 'helpers.dart';

void main() {
  testWidgets('Bulls & Cows leaderboard opens on the fewest guesses', (
    tester,
  ) async {
    final storage = FakeTrainingStorage();
    for (final (mode, guesses) in [
      (BullsAndCowsMode.chill, 9),
      (BullsAndCowsMode.quick, 4),
      (BullsAndCowsMode.sprint, 6),
    ]) {
      await storage.addScore(
        TrainingStorageService.bullsAndCowsKey(mode),
        TrainingScore(
          streak: guesses,
          totalTimeMs: 60000,
          playedAt: DateTime(2026, 12, 1),
        ),
        compareFn: TrainingScore.compareLowerBetter,
      );
    }

    await pumpTrainingApp(
      tester,
      TrainingHubScreen(
        storage: StorageService(),
        settings: testSettings(),
        trainingStorage: storage,
      ),
      size: const Size(600, 2000),
    );
    await tester.tap(find.text('Leaderboard'));
    await tester.pumpAndSettle();

    final segments = tester.widget<SegmentedButton<int>>(
      find.byType(SegmentedButton<int>),
    );
    // Quick's 4 guesses beat Chill's 9; "highest is best" picked Chill.
    expect(segments.selected, {1});
  });
}
