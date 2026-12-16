import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku/screens/training/bulls_and_cows_screen.dart';
import 'package:sudoku/screens/training/candidate_killer_screen.dart';
import 'package:sudoku/screens/training/challenges/bulls_and_cows_logic.dart';
import 'package:sudoku/screens/training/challenges/candidate_killer_challenge.dart';
import 'package:sudoku/screens/training/challenges/number_rush_challenge.dart';
import 'package:sudoku/screens/training/challenges/where_does_n_go_challenge.dart';
import 'package:sudoku/screens/training/number_rush_results_screen.dart';
import 'package:sudoku/screens/training/number_rush_screen.dart';
import 'package:sudoku/screens/training/where_does_n_go_screen.dart';
import 'package:sudoku/services/training_storage_service.dart';

import 'helpers.dart';

LogicalKeyboardKey _digitKey(int d) => switch (d) {
  0 => LogicalKeyboardKey.digit0,
  1 => LogicalKeyboardKey.digit1,
  2 => LogicalKeyboardKey.digit2,
  3 => LogicalKeyboardKey.digit3,
  4 => LogicalKeyboardKey.digit4,
  5 => LogicalKeyboardKey.digit5,
  6 => LogicalKeyboardKey.digit6,
  7 => LogicalKeyboardKey.digit7,
  8 => LogicalKeyboardKey.digit8,
  _ => LogicalKeyboardKey.digit9,
};

/// Finds a board cell by its screen-reader label.
Finder _cell(int row, int col) =>
    find.bySemanticsLabel(RegExp('^Row ${row + 1}, column ${col + 1},'));

Future<void> _launch(WidgetTester tester, Widget screen) async {
  await pumpTrainingApp(tester, LaunchPad(screen: screen));
  await tester.tap(find.text('launch'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  group('Number Rush', () {
    testWidgets('a full run: right answers, a wrong one, then results', (
      tester,
    ) async {
      final storage = FakeTrainingStorage();
      // Deal the same challenges the screen will.
      final dealer = Random(42);
      var last = 0;
      final answers = [
        for (var i = 0; i < 4; i++)
          (last = nextRushChallenge(
            dealer,
            houseTypes: NumberRushMode.chill.houseTypes,
            lastAnswer: last,
          ).answer),
      ];

      await _launch(
        tester,
        NumberRushScreen(
          mode: NumberRushMode.chill,
          settings: testSettings(),
          trainingStorage: storage,
          random: Random(42),
        ),
      );

      // Two answers typed, one tapped on the pad.
      await tester.sendKeyEvent(_digitKey(answers[0]));
      await tester.pump();
      await tester.sendKeyEvent(_digitKey(answers[1]));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Digit ${answers[2]}'));
      await tester.pump();
      expect(find.text('Score: 3'), findsOneWidget);

      final wrong = answers[3] == 9 ? 1 : answers[3] + 1;
      await tester.sendKeyEvent(_digitKey(wrong));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(NumberRushResultsScreen), findsOneWidget);
      expect(find.text('Wrong Answer'), findsOneWidget);
      expect(find.text('New Record!'), findsOneWidget);
      final board = storage.getLeaderboard(
        TrainingStorageService.numberRushKey(NumberRushMode.chill),
      );
      expect(board.single.streak, 3);
      expect(
        storage.lastPlayedKey,
        TrainingStorageService.numberRushKey(NumberRushMode.chill),
      );

      // Back to Training lands on the screen that launched the game.
      await tester.ensureVisible(find.text('Back to Training'));
      await tester.tap(find.text('Back to Training'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('launch'), findsOneWidget);
    });

    testWidgets('running out of time ends the run unranked at zero', (
      tester,
    ) async {
      final storage = FakeTrainingStorage();
      await _launch(
        tester,
        NumberRushScreen(
          mode: NumberRushMode.sprint,
          settings: testSettings(),
          trainingStorage: storage,
        ),
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Time\'s Up'), findsOneWidget);
      expect(storage.boards, isEmpty);
      expect(storage.saves, 1);
    });
  });

  group('Bulls & Cows', () {
    List<int> secretFor(int seed) =>
        generateSecret(Random(seed), allowRepeats: false);

    Future<void> typeGuess(WidgetTester tester, List<int> digits) async {
      for (final d in digits) {
        await tester.sendKeyEvent(_digitKey(d));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }

    testWidgets('cracking the code shows the results', (tester) async {
      final storage = FakeTrainingStorage();
      await _launch(
        tester,
        BullsAndCowsScreen(
          mode: BullsAndCowsMode.chill,
          settings: testSettings(),
          trainingStorage: storage,
          random: Random(7),
        ),
      );
      final secret = secretFor(7);
      await typeGuess(tester, secret.reversed.toList());
      await typeGuess(tester, secret);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Cracked it!'), findsOneWidget);
      expect(find.text('New Record!'), findsOneWidget);
      final key = TrainingStorageService.bullsAndCowsKey(
        BullsAndCowsMode.chill,
      );
      expect(storage.getBest(key)!.streak, 2);
    });

    testWidgets('leaving during the pause after a solve keeps the score', (
      tester,
    ) async {
      final storage = FakeTrainingStorage();
      await _launch(
        tester,
        BullsAndCowsScreen(
          mode: BullsAndCowsMode.quick,
          settings: testSettings(),
          trainingStorage: storage,
          random: Random(3),
        ),
      );
      await typeGuess(tester, secretFor(3));

      // The run is over, so back leaves without asking.
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('launch'), findsOneWidget);
      expect(find.text('Cracked it!'), findsNothing);
      final key = TrainingStorageService.bullsAndCowsKey(
        BullsAndCowsMode.quick,
      );
      expect(storage.getBest(key)?.streak, 1);
    });
  });

  group('Where Does N Go?', () {
    testWidgets('right cell scores, wrong cell ends the run', (tester) async {
      final storage = FakeTrainingStorage();
      final generated = <WhereDoesNGoChallenge>[];
      var seed = 0;
      await _launch(
        tester,
        WhereDoesNGoScreen(
          mode: WhereDoesNGoMode.chill,
          settings: testSettings(),
          trainingStorage: storage,
          generator: (request) async {
            final c = generateWhereDoesNGoChallenge((
              mode: request.mode,
              lastDigit: request.lastDigit,
              seed: ++seed,
            ))!;
            generated.add(c);
            return c;
          },
        ),
      );
      await tester.pump();

      final first = generated.first;
      expect(
        find.textContaining('Where does ${first.targetDigit} go in'),
        findsOneWidget,
      );
      await tester.tap(_cell(first.targetRow, first.targetCol));
      await tester.pump();
      expect(find.text('Score: 1'), findsOneWidget);

      // The second challenge was prefetched while the first was played,
      // and asked not to repeat the first one's digit.
      final second = generated[1];
      expect(second.targetDigit, isNot(first.targetDigit));
      final (wr, wc) = [for (var i = 0; i < 81; i++) (i ~/ 9, i % 9)]
          .firstWhere(
            (p) =>
                second.boardValues[p.$1][p.$2] == 0 &&
                p != (second.targetRow, second.targetCol),
          );
      await tester.tap(_cell(wr, wc));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Wrong Cell'), findsOneWidget);
      expect(
        storage
            .getLeaderboard(
              TrainingStorageService.whereDoesNGoKey(WhereDoesNGoMode.chill),
            )
            .single
            .streak,
        1,
      );
    });

    testWidgets('the clock waits while a challenge is generated', (
      tester,
    ) async {
      final never = Completer<WhereDoesNGoChallenge?>();
      await _launch(
        tester,
        WhereDoesNGoScreen(
          mode: WhereDoesNGoMode.sprint,
          settings: testSettings(),
          trainingStorage: FakeTrainingStorage(),
          generator: (_) => never.future,
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // Far past Sprint's 10 s: still waiting, run not over.
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Time\'s Up'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // A challenge arriving after the player left is ignored.
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.tap(find.text('Leave'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      never.complete(null);
      await tester.pump();
      expect(find.text('launch'), findsOneWidget);
    });
  });

  group('Candidate Killer', () {
    testWidgets('marking eliminations scores the round', (tester) async {
      final generated = <KillerChallenge>[];
      var seed = 0;
      await _launch(
        tester,
        CandidateKillerScreen(
          mode: CandidateKillerMode.chill,
          settings: testSettings(),
          trainingStorage: FakeTrainingStorage(),
          generator: (request) async {
            final c = generateKillerChallenge((
              mode: request.mode,
              recent: request.recent,
              counts: request.counts,
              seed: ++seed,
            ))!;
            generated.add(c);
            return c;
          },
        ),
      );
      await tester.pump();

      final c = generated.first;
      final (r, col, digit) = c.eliminations.first;
      await tester.tap(_cell(r, col));
      await tester.pump();
      await tester.sendKeyEvent(_digitKey(digit));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(find.text('Score: 1'), findsOneWidget);
      if (c.eliminations.length > 1) {
        // A partial answer: review what was missed, then carry on.
        expect(find.textContaining('You missed'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await tester.pump();
      }
      expect(find.textContaining('You missed'), findsNothing);
      expect(find.textContaining('Find the eliminations from'), findsOneWidget);
    });
  });
}
