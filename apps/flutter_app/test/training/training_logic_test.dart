import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku/screens/training/challenges/bulls_and_cows_logic.dart';
import 'package:sudoku/screens/training/challenges/candidate_fill_challenge.dart';
import 'package:sudoku/screens/training/challenges/candidate_killer_challenge.dart';
import 'package:sudoku/screens/training/challenges/challenge_support.dart';
import 'package:sudoku/screens/training/challenges/number_rush_challenge.dart';
import 'package:sudoku/screens/training/challenges/spot_the_pattern_challenge.dart';
import 'package:sudoku/screens/training/challenges/where_does_n_go_challenge.dart';
import 'package:sudoku/services/training_storage_service.dart';
import 'package:sudoku/widgets/training/training_format.dart';
import 'package:sudoku/widgets/training/training_keys.dart';
import 'package:sudoku_core/sudoku_core.dart';

void main() {
  group('time decay', () {
    test(
      'every mode starts at its starting time and floors at its minimum',
      () {
        final modes = <(int Function(int), int, int, int)>[
          for (final m in NumberRushMode.values)
            (m.timeForRound, m.startingTimeMs, m.minTimeMs, m.decayPerRoundMs),
          for (final m in WhereDoesNGoMode.values)
            (m.timeForRound, m.startingTimeMs, m.minTimeMs, m.decayPerRoundMs),
          for (final m in CandidateFillMode.values)
            (m.timeForRound, m.startingTimeMs, m.minTimeMs, m.decayPerRoundMs),
          for (final m in SpotThePatternMode.values)
            (m.timeForRound, m.startingTimeMs, m.minTimeMs, m.decayPerRoundMs),
          for (final m in CandidateKillerMode.values)
            (m.timeForRound, m.startingTimeMs, m.minTimeMs, m.decayPerRoundMs),
        ];
        for (final (timeFor, start, minimum, decay) in modes) {
          expect(timeFor(0), start);
          expect(timeFor(1), max(start - decay, minimum));
          expect(timeFor(1000), minimum);
        }
      },
    );

    test('Number Rush Sprint loses 100 ms a round down to 2 s', () {
      expect(NumberRushMode.sprint.timeForRound(10), 4000);
      expect(NumberRushMode.sprint.timeForRound(30), 2000);
      expect(NumberRushMode.sprint.timeForRound(31), 2000);
    });
  });

  group('formatTrainingTime', () {
    test('seconds with one decimal under a minute', () {
      expect(formatTrainingTime(0), '0.0s');
      expect(formatTrainingTime(12345), '12.3s');
      expect(formatTrainingTime(59900), '59.9s');
    });

    test('minutes and whole seconds from a minute on', () {
      expect(formatTrainingTime(60000), '1m 0s');
      expect(formatTrainingTime(125000), '2m 5s');
    });

    test('never shows 60 seconds', () {
      expect(formatTrainingTime(119600), '2m 0s');
    });
  });

  group('Number Rush', () {
    test('leaves exactly one cell empty, holding the answer', () {
      final random = Random(1);
      for (var i = 0; i < 200; i++) {
        final c = nextRushChallenge(
          random,
          houseTypes: HouseType.values,
          lastAnswer: 0,
        );
        expect(c.cells.where((v) => v == null), hasLength(1));
        final shown = c.cells.whereType<int>().toSet();
        expect(shown, hasLength(8));
        expect(shown.contains(c.answer), isFalse);
        expect({...shown, c.answer}, {1, 2, 3, 4, 5, 6, 7, 8, 9});
      }
    });

    test('never asks for the same digit twice in a row', () {
      final random = Random(2);
      var last = 0;
      for (var i = 0; i < 500; i++) {
        final c = nextRushChallenge(
          random,
          houseTypes: const [HouseType.box],
          lastAnswer: last,
        );
        expect(c.answer, isNot(last));
        last = c.answer;
      }
    });
  });

  group('Bulls & Cows', () {
    test('scores bulls and cows, matching each secret digit once', () {
      expect(scoreGuess([1, 2, 3, 4], [1, 2, 3, 4]), (bulls: 4, cows: 0));
      expect(scoreGuess([1, 2, 3, 4], [4, 3, 2, 1]), (bulls: 0, cows: 4));
      expect(scoreGuess([1, 2, 3, 4], [1, 3, 5, 6]), (bulls: 1, cows: 1));
      expect(scoreGuess([1, 1, 2, 2], [1, 2, 1, 0]), (bulls: 1, cows: 2));
      expect(scoreGuess([5, 5, 5, 5], [5, 0, 0, 0]), (bulls: 1, cows: 0));
    });

    test('secrets have four digits, distinct unless repeats are allowed', () {
      final random = Random(3);
      for (var i = 0; i < 200; i++) {
        final secret = generateSecret(random, allowRepeats: false);
        expect(secret, hasLength(4));
        expect(secret.toSet(), hasLength(4));
        expect(secret.every((d) => d >= 0 && d <= 9), isTrue);
      }
      final repeats = [
        for (var i = 0; i < 200; i++)
          generateSecret(random, allowRepeats: true),
      ];
      expect(repeats.any((s) => s.toSet().length < 4), isTrue);
    });
  });

  group('Where Does N Go?', () {
    test('finds the house from the board, not the hint text', () {
      // Row 1 holds 1-8 except at column 9; 9 can only go in R1C9.
      final board = Board.fromValues([
        [1, 2, 3, 4, 5, 6, 7, 8, 0],
        for (var r = 1; r < 9; r++) List.filled(9, 0),
      ]);
      computeCandidates(board);
      final house = hiddenSingleHouse(board, 9, 0, 8);
      expect(house, isNotNull);
      // Row 0 is scanned before column 8 and box 2.
      expect(house!.type, HouseType.row);
      expect(house.index, 0);
      // 9 also fits elsewhere in column 9, so R2C9 is no hidden single.
      expect(hiddenSingleHouse(board, 9, 1, 8), isNull);
    });

    for (final mode in WhereDoesNGoMode.values) {
      test('generates a valid ${mode.label} challenge', () {
        final c = generateWhereDoesNGoChallenge((
          mode: mode,
          lastDigit: 5,
          seed: 11,
        ))!;
        expect(c.targetDigit, isNot(5));
        expect(c.boardValues[c.targetRow][c.targetCol], 0);
        expect(
          houseCells(c.houseType, c.houseIndex),
          contains((c.targetRow, c.targetCol)),
        );
        // The digit is not already placed in the named house.
        for (final (r, col) in houseCells(c.houseType, c.houseIndex)) {
          expect(c.boardValues[r][col], isNot(c.targetDigit));
        }
      });
    }
  });

  group('Candidate Fill', () {
    test('candidatesFromValues drops digits seen in row, column and box', () {
      final values = [
        [1, 2, 3, 0, 0, 0, 0, 0, 0],
        [0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 4, 0, 0, 0, 0, 0, 0, 0],
        for (var r = 3; r < 8; r++) List.filled(9, 0),
        [5, 0, 0, 0, 0, 0, 0, 0, 0],
      ];
      expect(candidatesFromValues(values, 1, 0), {6, 7, 8, 9});
    });

    for (final mode in CandidateFillMode.values) {
      test('generates a valid ${mode.label} challenge', () {
        final c = generateCandidateFillChallenge((
          mode: mode,
          lastHouseType: null,
          lastHouseIndex: null,
          seed: 7,
        ))!;
        expect(mode.houseTypes, contains(c.houseType));
        expect(c.regionCells, houseCells(c.houseType, c.houseIndex));
        expect(
          c.emptyCells.length,
          inInclusiveRange(mode.minEmptyCells, mode.maxEmptyCells),
        );
        for (final cell in c.emptyCells) {
          final (r, col) = cell;
          expect(c.boardValues[r][col], 0);
          expect(
            c.correctCandidates[cell],
            candidatesFromValues(c.boardValues, r, col),
          );
          expect(c.correctCandidates[cell]!.length, greaterThanOrEqualTo(2));
        }
      });
    }

    test('explains missed and phantom candidates', () {
      final c = generateCandidateFillChallenge((
        mode: CandidateFillMode.chill,
        lastHouseType: null,
        lastHouseIndex: null,
        seed: 3,
      ))!;
      final cell = c.emptyCells.first;
      final correct = c.correctCandidates[cell]!;
      final missing = correct.first;
      final phantom = {1, 2, 3, 4, 5, 6, 7, 8, 9}.difference(correct).first;
      final player = {
        for (final e in c.correctCandidates.entries) e.key: {...e.value},
      };
      player[cell] = {...correct}
        ..remove(missing)
        ..add(phantom);

      final errors = candidateErrors(c, player);
      expect(errors, hasLength(2));
      expect(errors.where((e) => e.isMissed).single.digit, missing);
      expect(errors.where((e) => !e.isMissed).single.digit, phantom);
      expect(
        errors.where((e) => !e.isMissed).single.reason,
        contains('$phantom is already in'),
      );

      final summary = candidateSummary(c, player);
      expect(summary.missed, 1);
      expect(summary.phantom, 1);
      expect(summary.correct, summary.total - 1);
    });
  });

  group('Spot the Pattern', () {
    test('distractors are three distinct wrong answers from the pool', () {
      final random = Random(5);
      for (final mode in SpotThePatternMode.values) {
        final pool = patternPool(mode);
        for (final correct in pool) {
          for (final round in [0, 4, 8, 20]) {
            final picks = pickDistractors(
              correct,
              mode: mode,
              round: round,
              random: random,
            );
            expect(picks, hasLength(3));
            expect(picks.toSet(), hasLength(3));
            expect(picks, isNot(contains(correct)));
            expect(pool.containsAll(picks), isTrue);
          }
        }
      }
    });

    test('late Sprint rounds draw distractors from the same family', () {
      final picks = pickDistractors(
        StrategyType.nakedPair,
        mode: SpotThePatternMode.sprint,
        round: 20,
        random: Random(1),
      );
      const tuples = {
        StrategyType.hiddenPair,
        StrategyType.nakedTriple,
        StrategyType.hiddenTriple,
        StrategyType.nakedQuad,
        StrategyType.hiddenQuad,
      };
      expect(tuples.containsAll(picks), isTrue);
    });

    test('generates a Chill round with the answer among four options', () {
      final c = generatePatternChallenge((
        mode: SpotThePatternMode.chill,
        round: 0,
        recent: const [],
        counts: const {},
        seed: 9,
      ))!;
      expect(c.options, hasLength(4));
      expect(c.options.toSet(), hasLength(4));
      expect(c.options, contains(c.correctStrategy));
      expect(
        patternPool(SpotThePatternMode.chill),
        contains(c.correctStrategy),
      );
      expect(c.step.strategy, c.correctStrategy);
    });
  });

  group('every strategy-game mode finds a round', () {
    for (final mode in SpotThePatternMode.values) {
      test('Spot the Pattern ${mode.label}', () {
        final c = generatePatternChallenge((
          mode: mode,
          round: 0,
          recent: const [],
          counts: const {},
          seed: 21,
        ));
        expect(c, isNotNull);
        expect(patternPool(mode), contains(c!.correctStrategy));
      });
    }
    for (final mode in CandidateKillerMode.values) {
      // Chill used to draw only Easy puzzles, which never need its
      // strategies: generation searched forever and froze the app.
      test('Candidate Killer ${mode.label}', () {
        final c = generateKillerChallenge((
          mode: mode,
          recent: const [],
          counts: const {},
          seed: 21,
        ));
        expect(c, isNotNull);
        expect(killerPool(mode), contains(c!.step.strategy));
        expect(c.eliminations, isNotEmpty);
      });
    }
  });

  group('Candidate Killer', () {
    test('generates a Chill round with eliminations among the candidates', () {
      final c = generateKillerChallenge((
        mode: CandidateKillerMode.chill,
        recent: const [],
        counts: const {},
        seed: 4,
      ))!;
      expect(killerPool(CandidateKillerMode.chill), contains(c.step.strategy));
      expect(c.eliminations, isNotEmpty);
      for (final (r, col, d) in c.eliminations) {
        expect(c.candidates[r * 9 + col], contains(d));
      }
      expect(c.highlightCells, isNotEmpty);
      expect(c.regionHintCells, isEmpty);
    });

    test('region hint covers the houses holding eliminations', () {
      final cells = regionHintCells(const [
        Elimination(0, 3, 5),
        Elimination(0, 7, 5),
      ]);
      // One row, two columns and two boxes: all within the limit of two.
      expect(cells, containsAll(houseCells(HouseType.row, 0)));
      expect(cells, containsAll(houseCells(HouseType.box, 1)));
      expect(cells, containsAll(houseCells(HouseType.box, 2)));
      expect(cells, containsAll(houseCells(HouseType.column, 3)));
      expect(cells, containsAll(houseCells(HouseType.column, 7)));
    });

    test('region hint falls back to the cells when houses are spread', () {
      final cells = regionHintCells(const [
        Elimination(0, 0, 1),
        Elimination(4, 4, 1),
        Elimination(8, 8, 1),
      ]);
      expect(cells, {(0, 0), (4, 4), (8, 8)});
    });
  });

  group('strategy history', () {
    test('keeps the last three strategies and counts each', () {
      var history = (
        recent: const <StrategyType>[],
        counts: const <StrategyType, int>{},
      );
      for (final s in [
        StrategyType.xWing,
        StrategyType.nakedPair,
        StrategyType.xWing,
        StrategyType.hiddenPair,
      ]) {
        history = recordStrategy(history.recent, history.counts, s);
      }
      expect(history.recent, [
        StrategyType.nakedPair,
        StrategyType.xWing,
        StrategyType.hiddenPair,
      ]);
      expect(history.counts[StrategyType.xWing], 2);
    });
  });

  group('background generation', () {
    // Requests and challenges cross an isolate boundary, so everything in
    // them must be sendable.
    test('every game generates in a background isolate', () async {
      final wdng =
          await generateInBackground<
            WhereDoesNGoRequest,
            WhereDoesNGoChallenge
          >(generateWhereDoesNGoChallenge, (
            mode: WhereDoesNGoMode.quick,
            lastDigit: 0,
            seed: 1,
          ));
      expect(wdng, isNotNull);
      final fill =
          await generateInBackground<
            CandidateFillRequest,
            CandidateFillChallenge
          >(generateCandidateFillChallenge, (
            mode: CandidateFillMode.chill,
            lastHouseType: HouseType.box,
            lastHouseIndex: 4,
            seed: 1,
          ));
      expect(fill, isNotNull);
      final pattern =
          await generateInBackground<PatternRequest, PatternChallenge>(
            generatePatternChallenge,
            (
              mode: SpotThePatternMode.chill,
              round: 3,
              recent: const [StrategyType.nakedPair],
              counts: const {StrategyType.nakedPair: 1},
              seed: 1,
            ),
          );
      expect(pattern?.step.strategy, pattern?.correctStrategy);
      final killer = await generateInBackground<KillerRequest, KillerChallenge>(
        generateKillerChallenge,
        (
          mode: CandidateKillerMode.quick,
          recent: const [],
          counts: const {},
          seed: 1,
        ),
      );
      expect(killer?.eliminations, isNotEmpty);
    });
  });

  group('ChallengePrefetcher', () {
    test('retries when generation gives up', () async {
      var calls = 0;
      final prefetcher = ChallengePrefetcher<int>()
        ..prefetch(() async => ++calls < 3 ? null : 42);
      expect(await prefetcher.take(), 42);
      expect(calls, 3);
    });

    test('reports failure once retries run out', () async {
      final prefetcher = ChallengePrefetcher<int>()..prefetch(() async => null);
      expect(await prefetcher.take(retries: 1), isNull);
    });
  });

  group('keyboard helpers', () {
    test('digits from the top row and the numpad', () {
      expect(digitForKey(LogicalKeyboardKey.digit7), 7);
      expect(digitForKey(LogicalKeyboardKey.numpad0), 0);
      expect(digitForKey(LogicalKeyboardKey.keyA), isNull);
    });

    test('cursor skips unselectable cells and stops at the edge', () {
      bool evenColumns(int r, int c) => c.isEven;
      expect(moveBoardCursor(null, (0, 1), selectable: evenColumns), (0, 0));
      expect(moveBoardCursor((0, 0), (0, 1), selectable: evenColumns), (0, 2));
      expect(moveBoardCursor((0, 8), (0, 1), selectable: evenColumns), (0, 8));
      expect(moveBoardCursor((0, 4), (-1, 0)), (0, 4));
      expect(moveBoardCursor((4, 4), (1, 0)), (5, 4));
    });
  });
}
