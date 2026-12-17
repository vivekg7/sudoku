import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/training/bulls_and_cows_results_screen.dart';
import 'package:sudoku/screens/training/bulls_and_cows_screen.dart';
import 'package:sudoku/screens/training/candidate_fill_results_screen.dart';
import 'package:sudoku/screens/training/candidate_fill_screen.dart';
import 'package:sudoku/screens/training/candidate_killer_results_screen.dart';
import 'package:sudoku/screens/training/candidate_killer_screen.dart';
import 'package:sudoku/screens/training/challenges/bulls_and_cows_logic.dart';
import 'package:sudoku/screens/training/challenges/candidate_fill_challenge.dart';
import 'package:sudoku/screens/training/challenges/candidate_killer_challenge.dart';
import 'package:sudoku/screens/training/challenges/number_rush_challenge.dart';
import 'package:sudoku/screens/training/challenges/spot_the_pattern_challenge.dart';
import 'package:sudoku/screens/training/challenges/where_does_n_go_challenge.dart';
import 'package:sudoku/screens/training/number_rush_results_screen.dart';
import 'package:sudoku/screens/training/number_rush_screen.dart';
import 'package:sudoku/screens/training/spot_the_pattern_results_screen.dart';
import 'package:sudoku/screens/training/spot_the_pattern_screen.dart';
import 'package:sudoku/screens/training/training_hub_screen.dart';
import 'package:sudoku/screens/training/where_does_n_go_results_screen.dart';
import 'package:sudoku/screens/training/where_does_n_go_screen.dart';
import 'package:sudoku/services/storage_service.dart';
import 'package:sudoku/services/training_storage_service.dart';

import 'helpers.dart';

// Challenges generated once, synchronously, for every layout.
final _wdng = generateWhereDoesNGoChallenge((
  mode: WhereDoesNGoMode.chill,
  lastDigit: 0,
  seed: 1,
))!;
final _fill = generateCandidateFillChallenge((
  mode: CandidateFillMode.quick,
  lastHouseType: null,
  lastHouseIndex: null,
  seed: 1,
))!;
final _pattern = generatePatternChallenge((
  mode: SpotThePatternMode.chill,
  round: 0,
  recent: const [],
  counts: const {},
  seed: 1,
))!;
final _killer = generateKillerChallenge((
  mode: CandidateKillerMode.quick,
  recent: const [],
  counts: const {},
  seed: 1,
))!;
final _score = TrainingScore(
  streak: 12,
  totalTimeMs: 95400,
  playedAt: DateTime(2026, 12, 1),
);

Map<String, Widget Function(FakeTrainingStorage)> _screens() {
  final settings = testSettings();
  return {
    'Number Rush': (s) => NumberRushScreen(
      mode: NumberRushMode.sprint,
      settings: settings,
      trainingStorage: s,
    ),
    'Where Does N Go?': (s) => WhereDoesNGoScreen(
      mode: WhereDoesNGoMode.chill,
      settings: settings,
      trainingStorage: s,
      generator: (_) async => _wdng,
    ),
    'Candidate Fill': (s) => CandidateFillScreen(
      mode: CandidateFillMode.quick,
      settings: settings,
      trainingStorage: s,
      generator: (_) async => _fill,
    ),
    'Bulls & Cows': (s) => BullsAndCowsScreen(
      mode: BullsAndCowsMode.sprint,
      settings: settings,
      trainingStorage: s,
    ),
    'Spot the Pattern': (s) => SpotThePatternScreen(
      mode: SpotThePatternMode.chill,
      settings: settings,
      trainingStorage: s,
      generator: (_) async => _pattern,
    ),
    'Candidate Killer': (s) => CandidateKillerScreen(
      mode: CandidateKillerMode.quick,
      settings: settings,
      trainingStorage: s,
      generator: (_) async => _killer,
    ),
    'Number Rush results': (s) => NumberRushResultsScreen(
      score: _score,
      rank: 3,
      mode: NumberRushMode.sprint,
      wrongAnswer: 4,
      challenge: const RushChallenge(
        houseType: HouseType.row,
        cells: [1, 2, 3, null, 5, 6, 7, 8, 9],
        answer: 4,
      ),
      settings: settings,
      trainingStorage: s,
    ),
    'Where Does N Go? results': (s) => WhereDoesNGoResultsScreen(
      score: _score,
      rank: 1,
      mode: WhereDoesNGoMode.chill,
      wrongCell: null,
      challenge: _wdng,
      settings: settings,
      trainingStorage: s,
    ),
    'Candidate Fill results': (s) => CandidateFillResultsScreen(
      score: _score,
      rank: null,
      mode: CandidateFillMode.quick,
      timedOut: false,
      challenge: _fill,
      playerCandidates: {
        for (final cell in _fill.emptyCells) cell: {1, 2},
      },
      settings: settings,
      trainingStorage: s,
    ),
    'Bulls & Cows results': (s) => BullsAndCowsResultsScreen(
      score: _score,
      rank: null,
      mode: BullsAndCowsMode.sprint,
      solved: false,
      secret: const [1, 2, 3, 4],
      guesses: const [
        BullsAndCowsGuess(digits: [1, 3, 5, 7], bulls: 1, cows: 1),
        BullsAndCowsGuess.timedOut(),
      ],
      settings: settings,
      trainingStorage: s,
    ),
    'Spot the Pattern results': (s) => SpotThePatternResultsScreen(
      score: _score,
      rank: 2,
      mode: SpotThePatternMode.chill,
      wrongAnswer: _pattern.options.firstWhere(
        (o) => o != _pattern.correctStrategy,
      ),
      challenge: _pattern,
      roundHistory: [(_pattern.correctStrategy, false)],
      settings: settings,
      trainingStorage: s,
    ),
    'Candidate Killer results': (s) => CandidateKillerResultsScreen(
      score: _score,
      rank: null,
      mode: CandidateKillerMode.quick,
      timedOut: false,
      challenge: _killer,
      markedEliminations: {_killer.eliminations.first, (0, 0, 9)},
      correctEliminations: _killer.eliminations,
      roundHistory: [(_killer.step.strategy, 1, 3)],
      settings: settings,
      trainingStorage: s,
    ),
    'Training hub': (s) => TrainingHubScreen(
      storage: StorageService(),
      settings: settings,
      trainingStorage: s,
    ),
  };
}

void main() {
  const layouts = {
    'phone, 2x text': (Size(360, 740), 2.0),
    'tablet landscape': (Size(1280, 800), 1.0),
    'short desktop window, 1.5x text': (Size(1000, 560), 1.5),
  };

  for (final MapEntry(key: name, value: build) in _screens().entries) {
    for (final MapEntry(key: layout, value: (size, scale)) in layouts.entries) {
      testWidgets('$name lays out on a $layout', (tester) async {
        final storage = FakeTrainingStorage();
        await storage.addScore('numberRush_sprint', _score);
        await pumpTrainingApp(
          tester,
          build(storage),
          size: size,
          textScale: scale,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('results show the leaderboard position', (tester) async {
    await pumpTrainingApp(
      tester,
      _screens()['Number Rush results']!(FakeTrainingStorage()),
    );
    expect(find.text('#3 on the leaderboard'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('1m 35s'), findsOneWidget);
  });
}
