import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/services/settings_service.dart';
import 'package:sudoku/services/training_storage_service.dart';
import 'package:sudoku/theme/app_theme.dart';

/// Leaderboards kept in memory: the real service writes a file, and file
/// I/O never completes inside a widget test's fake-async zone.
class FakeTrainingStorage extends TrainingStorageService {
  final Map<String, List<TrainingScore>> boards = {};
  int saves = 0;

  @override
  Future<void> save() async {
    saves++;
    notifyListeners();
  }

  @override
  Future<int?> addScore(
    String key,
    TrainingScore score, {
    int Function(TrainingScore, TrainingScore)? compareFn,
  }) async {
    final board = boards.putIfAbsent(key, () => [])
      ..add(score)
      ..sort(compareFn ?? TrainingScore.compare);
    if (board.length > 10) board.removeRange(10, board.length);
    saves++;
    notifyListeners();
    final rank = board.indexOf(score);
    return rank == -1 ? null : rank + 1;
  }

  @override
  List<TrainingScore> getLeaderboard(String key) =>
      List.unmodifiable(boards[key] ?? const []);

  @override
  TrainingScore? getBest(String key) {
    final board = boards[key];
    return board == null || board.isEmpty ? null : board.first;
  }
}

/// Settings with defaults; never touches disk.
SettingsService testSettings() => SettingsService();

/// Pumps [home] inside the app's theme.
Future<void> pumpTrainingApp(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(400, 800),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      // A plain theme plus the app's colour extension, which the
      // walkthrough board needs.
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1565C0),
        extensions: const [SudokuColors.light],
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

/// A host page with a button that pushes [screen], so tests can watch the
/// screen pop back.
class LaunchPad extends StatelessWidget {
  final Widget screen;

  const LaunchPad({super.key, required this.screen});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => screen)),
          child: const Text('launch'),
        ),
      ),
    );
  }
}
