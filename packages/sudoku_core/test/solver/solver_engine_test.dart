import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

void main() {
  late Solver solver;

  setUp(() {
    solver = Solver();
  });

  group('Solver.solve', () {
    test('solves a singles-only puzzle', () {
      // A puzzle solvable with only naked and hidden singles.
      final board = Board.fromString(
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079',
      );

      final result = solver.solve(board);

      expect(result.isSolved, isTrue);
      expect(result.steps, isNotEmpty);
      // Every step should be a naked or hidden single.
      for (final step in result.steps) {
        expect(
          step.strategy,
          isIn([StrategyType.nakedSingle, StrategyType.hiddenSingle]),
        );
      }
    });

    test('original board is not modified', () {
      final board = Board.fromString(
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079',
      );
      final originalFlat = board.toFlatString();

      solver.solve(board);

      expect(board.toFlatString(), equals(originalFlat));
    });

    test('returns isSolved=false for an invalid/unsolvable puzzle', () {
      // Two 9s in the same row - unsolvable.
      final board = Board.fromString(
        '990000000'
        '000000000'
        '000000000'
        '000000000'
        '000000000'
        '000000000'
        '000000000'
        '000000000'
        '000000000',
      );

      final result = solver.solve(board);

      expect(result.isSolved, isFalse);
    });

    test('solves an already-solved board with zero steps', () {
      final board = Board.fromString(
        '534678912'
        '672195348'
        '198342567'
        '859761423'
        '426853791'
        '713924856'
        '961537284'
        '287419635'
        '345286179',
      );

      final result = solver.solve(board);

      expect(result.isSolved, isTrue);
      expect(result.steps, isEmpty);
      expect(result.difficulty, Difficulty.beginner);
    });

    test('solve path steps apply correctly to reach solved state', () {
      final board = Board.fromString(
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079',
      );

      final result = solver.solve(board);

      // Verify by replaying steps on a fresh clone.
      final replay = board.clone();
      computeCandidates(replay);
      for (final step in result.steps) {
        for (final p in step.placements) {
          final cell = replay.getCell(p.row, p.col);
          cell.setValue(p.value);
          cell.setCandidates(CandidateSet.of([]));
          for (final peer in replay.peers(p.row, p.col)) {
            peer.removeCandidate(p.value);
          }
        }
        for (final e in step.eliminations) {
          replay.getCell(e.row, e.col).removeCandidate(e.value);
        }
      }
      expect(replay.isSolved, isTrue);
    });

    test('solves without backtracking when useBacktracking is false', () {
      final board = Board.fromString(
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079',
      );

      final result = solver.solve(board, useBacktracking: false);

      expect(result.isSolved, isTrue);
      for (final step in result.steps) {
        expect(step.strategy, isNot(StrategyType.backtracking));
      }
    });
  });

  group('Solver.nextStep', () {
    test('returns the easiest applicable strategy', () {
      final board = Board.fromString(
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079',
      );
      computeCandidates(board);

      final step = solver.nextStep(board);

      expect(step, isNotNull);
      // Should find a single (naked or hidden) first.
      expect(
        step!.strategy,
        isIn([StrategyType.nakedSingle, StrategyType.hiddenSingle]),
      );
    });

    test('returns null for a solved board', () {
      final board = Board.fromString(
        '534678912'
        '672195348'
        '198342567'
        '859761423'
        '426853791'
        '713924856'
        '961537284'
        '287419635'
        '345286179',
      );
      computeCandidates(board);

      expect(solver.nextStep(board), isNull);
    });
  });

  group('Solver.classifyPuzzle', () {
    List<SolveStep> path(List<StrategyType> advanced, {int singles = 30}) => [
      ...List.generate(
        singles,
        (_) => const SolveStep(strategy: StrategyType.hiddenSingle),
      ),
      for (final s in advanced) SolveStep(strategy: s),
    ];

    test('empty steps is beginner', () {
      expect(Solver.classifyPuzzle(steps: []), Difficulty.beginner);
    });

    test('singles only is beginner, however long the solve', () {
      // Givens and step count no longer push a puzzle up a level.
      final steps = [
        ...path([], singles: 30),
        ...List.generate(
          30,
          (_) => const SolveStep(strategy: StrategyType.nakedSingle),
        ),
      ];
      expect(Solver.classifyPuzzle(steps: steps), Difficulty.beginner);
    });

    test('level is the tier of the hardest strategy used', () {
      expect(
        Solver.classifyPuzzle(steps: path([StrategyType.pointingPair])),
        Difficulty.easy,
      );
      expect(
        Solver.classifyPuzzle(steps: path([StrategyType.xWing])),
        Difficulty.medium,
      );
      expect(
        Solver.classifyPuzzle(
          steps: path([StrategyType.nakedPair, StrategyType.xyWing]),
        ),
        Difficulty.hard,
      );
      expect(
        Solver.classifyPuzzle(steps: path([StrategyType.simpleColoring])),
        Difficulty.expert,
      );
      expect(
        Solver.classifyPuzzle(steps: path([StrategyType.almostLockedSet])),
        Difficulty.master,
      );
    });

    test('many uses of a strategy do not raise the level', () {
      final steps = path(List.filled(8, StrategyType.nakedPair));
      expect(Solver.classifyPuzzle(steps: steps), Difficulty.easy);
    });

    test('every level grades as the tier of its reference strategies', () {
      for (final info in difficultyReference) {
        for (final s in info.strategies) {
          expect(
            Solver.classifyPuzzle(steps: path([s])),
            info.difficulty,
            reason: s.label,
          );
        }
      }
    });

    test('backtracking grades as master, wrong-value steps add nothing', () {
      expect(
        Solver.classifyPuzzle(steps: path([StrategyType.backtracking])),
        Difficulty.master,
      );
      expect(
        Solver.classifyPuzzle(steps: path([StrategyType.wrongValue])),
        Difficulty.beginner,
      );
    });
  });

  group('Solver strategy order', () {
    test('strategies run in ascending weight order', () {
      final order = Solver.strategyOrder;
      for (var i = 1; i < order.length; i++) {
        expect(
          order[i].weight,
          greaterThanOrEqualTo(order[i - 1].weight),
          reason: '${order[i].label} runs after ${order[i - 1].label}',
        );
      }
    });

    test('forcing chain is the last resort before backtracking', () {
      final order = Solver.strategyOrder;
      expect(order.last, StrategyType.forcingChain);
      expect(
        order.indexOf(StrategyType.almostLockedSet),
        lessThan(order.indexOf(StrategyType.forcingChain)),
      );
      expect(
        order.indexOf(StrategyType.sueDeCoq),
        lessThan(order.indexOf(StrategyType.forcingChain)),
      );
    });

    test('unique rectangles run before XY-Wing and XYZ-Wing', () {
      final order = Solver.strategyOrder;
      expect(
        order.indexOf(StrategyType.uniqueRectangleType1),
        lessThan(order.indexOf(StrategyType.xyWing)),
      );
    });

    test('a tier-capped solve gives up on harder puzzles', () {
      // Needs a pointing pair (Easy).
      final board = Board.fromString(
        '007005000'
        '800200601'
        '000380709'
        '080020145'
        '905000802'
        '172050030'
        '709013000'
        '608002007'
        '000700500',
      );
      final full = solver.solve(board, useBacktracking: false);
      expect(full.isSolved, isTrue);
      expect(full.difficulty, Difficulty.easy);

      final capped = solver.solve(
        board,
        useBacktracking: false,
        maxTier: Difficulty.beginner,
      );
      expect(capped.isSolved, isFalse);
      for (final step in capped.steps) {
        expect(step.strategy.tier, Difficulty.beginner);
      }
    });

    test('a capped solve that succeeds matches the uncapped solve', () {
      final board = Board.fromString(
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079',
      );
      final full = solver.solve(board);
      final capped = solver.solve(board, maxTier: full.difficulty);
      expect(capped.isSolved, isTrue);
      expect(
        capped.steps.map((s) => s.toString()),
        full.steps.map((s) => s.toString()),
      );
    });
  });

  group('StrategyType', () {
    test('weights never decrease from one tier to the next', () {
      for (final a in StrategyType.values.where((s) => s.isLogical)) {
        for (final b in StrategyType.values.where((s) => s.isLogical)) {
          if (a.tier.index < b.tier.index) {
            expect(
              a.weight,
              lessThan(b.weight),
              reason:
                  '${a.label} (${a.tier.label}) vs ${b.label} '
                  '(${b.tier.label})',
            );
          }
        }
      }
    });

    test('backtracking outweighs every logical strategy', () {
      for (final s in StrategyType.values.where((s) => s.isLogical)) {
        expect(StrategyType.backtracking.weight, greaterThan(s.weight));
      }
    });

    test('hardestOf ranks by weight, not declaration order', () {
      // XY-Wing is declared before Unique Rectangle Type 1 but weighs more.
      expect(
        StrategyType.hardestOf([
          StrategyType.xyWing,
          StrategyType.uniqueRectangleType1,
        ]),
        StrategyType.xyWing,
      );
      expect(StrategyType.hardestOf(const []), isNull);
    });
  });

  group('Solver.classifyDifficulty (per-strategy)', () {
    test('hidden/naked singles are beginner', () {
      expect(
        Solver.classifyDifficulty(StrategyType.hiddenSingle),
        Difficulty.beginner,
      );
      expect(
        Solver.classifyDifficulty(StrategyType.nakedSingle),
        Difficulty.beginner,
      );
    });

    test('pairs and intersections are easy', () {
      expect(
        Solver.classifyDifficulty(StrategyType.nakedPair),
        Difficulty.easy,
      );
      expect(
        Solver.classifyDifficulty(StrategyType.pointingPair),
        Difficulty.easy,
      );
      expect(
        Solver.classifyDifficulty(StrategyType.boxLineReduction),
        Difficulty.easy,
      );
    });

    test('triples/quads and fish are medium', () {
      expect(
        Solver.classifyDifficulty(StrategyType.nakedTriple),
        Difficulty.medium,
      );
      expect(Solver.classifyDifficulty(StrategyType.xWing), Difficulty.medium);
      expect(
        Solver.classifyDifficulty(StrategyType.swordfish),
        Difficulty.medium,
      );
    });

    test('wings and unique rectangles are hard', () {
      expect(Solver.classifyDifficulty(StrategyType.xyWing), Difficulty.hard);
      expect(
        Solver.classifyDifficulty(StrategyType.uniqueRectangleType1),
        Difficulty.hard,
      );
      expect(
        Solver.classifyDifficulty(StrategyType.jellyfish),
        Difficulty.hard,
      );
    });

    test('coloring and chains are expert', () {
      expect(
        Solver.classifyDifficulty(StrategyType.simpleColoring),
        Difficulty.expert,
      );
      expect(
        Solver.classifyDifficulty(StrategyType.xyChain),
        Difficulty.expert,
      );
    });

    test('forcing chain / ALS / backtracking are master', () {
      expect(
        Solver.classifyDifficulty(StrategyType.forcingChain),
        Difficulty.master,
      );
      expect(
        Solver.classifyDifficulty(StrategyType.backtracking),
        Difficulty.master,
      );
    });

    test('covers all strategy types', () {
      for (final type in StrategyType.values) {
        expect(() => Solver.classifyDifficulty(type), returnsNormally);
      }
    });
  });

  group('SolveResult', () {
    test('hardestStrategy ranks by weight', () {
      // Forcing Chain is declared before ALS but weighs more.
      final result = SolveResult(
        steps: [
          SolveStep(strategy: StrategyType.forcingChain),
          SolveStep(strategy: StrategyType.almostLockedSet),
        ],
        difficulty: Difficulty.master,
        isSolved: true,
      );
      expect(result.hardestStrategy, StrategyType.forcingChain);

      final hard = SolveResult(
        steps: [
          SolveStep(strategy: StrategyType.xyzWing),
          SolveStep(strategy: StrategyType.uniqueRectangleType1),
        ],
        difficulty: Difficulty.hard,
        isSolved: true,
      );
      // UR1 is declared after XYZ-Wing but is lighter.
      expect(hard.hardestStrategy, StrategyType.xyzWing);
    });

    test('hardestStrategy returns the most advanced strategy used', () {
      final result = SolveResult(
        steps: [
          SolveStep(strategy: StrategyType.nakedSingle),
          SolveStep(strategy: StrategyType.xWing),
          SolveStep(strategy: StrategyType.hiddenSingle),
        ],
        difficulty: Difficulty.medium,
        isSolved: true,
      );

      expect(result.hardestStrategy, StrategyType.xWing);
    });

    test('hardestStrategy returns null for empty steps', () {
      final result = SolveResult(
        steps: [],
        difficulty: Difficulty.beginner,
        isSolved: true,
      );

      expect(result.hardestStrategy, isNull);
    });
  });
}
