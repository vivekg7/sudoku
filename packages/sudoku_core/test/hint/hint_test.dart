import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

/// Helper: extracts a [Hint] from a [HintResult], or returns null.
Hint? _extractHint(HintResult result) => switch (result) {
  HintFound(:final hint) => hint,
  HintNeedsCandidates(:final placementHint) => placementHint,
  HintNotAvailable() => null,
};

/// Creates a board with candidates already filled so the hint generator
/// goes through the candidate-aware path.
Board _boardWithCandidates(String flat) {
  final board = Board.fromString(flat);
  computeCandidates(board);
  return board;
}

void main() {
  group('Hint', () {
    test('textForLevel returns correct text for each level', () {
      final hint = Hint(
        step: SolveStep(strategy: StrategyType.nakedSingle),
        nudge: 'nudge text',
        strategyHint: 'strategy text',
        answer: 'answer text',
      );

      expect(hint.textForLevel(HintLevel.nudge), 'nudge text');
      expect(hint.textForLevel(HintLevel.strategy), 'strategy text');
      expect(hint.textForLevel(HintLevel.answer), 'answer text');
    });
  });

  group('HintGenerator', () {
    late HintGenerator hintGen;

    setUp(() {
      hintGen = HintGenerator();
    });

    test('returns HintNotAvailable for a solved board', () {
      final board = _boardWithCandidates(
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

      final result = hintGen.generateHint(board);
      expect(result, isA<HintNotAvailable>());
    });

    test('returns HintNeedsCandidates for board without candidates', () {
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

      final result = hintGen.generateHint(board);
      expect(result, isA<HintNeedsCandidates>());

      final hint = (result as HintNeedsCandidates).placementHint;
      expect(hint, isNotNull);
      expect(hint!.nudge, isNotEmpty);
    });

    test('generates a hint for board with candidates', () {
      final board = _boardWithCandidates(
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

      final result = hintGen.generateHint(board);
      final hint = _extractHint(result);

      expect(hint, isNotNull);
      expect(hint!.nudge, isNotEmpty);
      expect(hint.strategyHint, isNotEmpty);
      expect(hint.answer, isNotEmpty);
    });

    test('nudge layer mentions a region but not the exact cell', () {
      final board = _boardWithCandidates(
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

      final hint = _extractHint(hintGen.generateHint(board))!;

      // Nudge should mention a region (box, row, or column) but not "R_C_".
      expect(
        hint.nudge,
        anyOf(contains('box'), contains('row'), contains('column')),
      );
      expect(hint.nudge, isNot(contains('R')));
    });

    test('strategy layer mentions the strategy name', () {
      final board = _boardWithCandidates(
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

      final hint = _extractHint(hintGen.generateHint(board))!;
      expect(hint.strategyHint, contains(hint.step.strategy.label));
    });

    test('answer layer contains exact cell coordinates', () {
      final board = _boardWithCandidates(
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

      final hint = _extractHint(hintGen.generateHint(board))!;
      expect(hint.answer, matches(RegExp(r'R\dC\d')));
    });

    test('each layer reveals progressively more information', () {
      final board = _boardWithCandidates(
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

      final hint = _extractHint(hintGen.generateHint(board))!;

      expect(hint.nudge, isNot(equals(hint.strategyHint)));
      expect(hint.strategyHint, isNot(equals(hint.answer)));
      expect(hint.nudge, isNot(equals(hint.answer)));
    });

    test('hint fast-forwards past already-applied eliminations', () {
      final board = _boardWithCandidates(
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

      // Get the first hint.
      final result1 = hintGen.generateHint(board);
      final hint1 = _extractHint(result1)!;

      // Apply its effects to the board.
      final solver = Solver();
      solver.applyStep(board, hint1.step);

      // Request a second hint — should be different.
      final result2 = hintGen.generateHint(board);
      final hint2 = _extractHint(result2)!;

      // At least one of strategy or description should differ.
      final sameStrategy = hint2.step.strategy == hint1.step.strategy;
      final sameDescription = hint2.step.description == hint1.step.description;
      expect(sameStrategy && sameDescription, isFalse);
    });

    test('nudge for placement step mentions the digit', () {
      final board = _boardWithCandidates(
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

      final hint = _extractHint(hintGen.generateHint(board))!;

      if (hint.step.placements.isNotEmpty) {
        final digit = hint.step.placements.first.value.toString();
        expect(hint.nudge, contains(digit));
      }
    });

    test('answer for placement step says Place', () {
      final board = _boardWithCandidates(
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

      final hint = _extractHint(hintGen.generateHint(board))!;

      if (hint.step.placements.isNotEmpty) {
        expect(hint.answer, contains('Place'));
      }
    });
  });

  group('HintGenerator wrong notes', () {
    const puzzle =
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079';
    const solved =
        '534678912'
        '672195348'
        '198342567'
        '859761423'
        '426853791'
        '713924856'
        '961537284'
        '287419635'
        '345286179';

    late HintGenerator hintGen;
    late Board solution;
    late Board initial;

    setUp(() {
      hintGen = HintGenerator();
      solution = Board.fromString(solved);
      initial = Board.fromString(puzzle);
    });

    test('flags a cell whose notes exclude its correct digit', () {
      final board = _boardWithCandidates(puzzle);
      // R1C3's answer is 4; the player removed it from the notes.
      expect(board.getCell(0, 2).candidates, contains(4));
      board.getCell(0, 2).removeCandidate(4);

      final hint = _extractHint(
        hintGen.generateHint(board, solution: solution, initialBoard: initial),
      )!;

      expect(hint.step.strategy, StrategyType.wrongNote);
      expect(hint.step.involvedCells, [(row: 0, col: 2)]);
      // Layer 1 names no cell, layer 2 a box, layer 3 the exact cell.
      expect(hint.nudge, isNot(matches(RegExp(r'R\dC\d'))));
      expect(hint.strategyHint, contains('box 1'));
      expect(hint.answer, contains('R1C3'));
      // The digit itself is never given away.
      expect(hint.answer, isNot(contains('4')));
    });

    test('detects wrong notes without a solution, from logic alone', () {
      final board = _boardWithCandidates(puzzle);
      board.getCell(0, 2).removeCandidate(4);

      final hint = _extractHint(hintGen.generateHint(board))!;
      expect(hint.step.strategy, StrategyType.wrongNote);
    });

    test('wrong values are reported before wrong notes', () {
      final board = _boardWithCandidates(puzzle);
      board.getCell(0, 2).removeCandidate(4);
      board.getCell(0, 3).setValue(9); // answer is 6

      final hint = _extractHint(
        hintGen.generateHint(board, solution: solution, initialBoard: initial),
      )!;
      expect(hint.step.strategy, StrategyType.wrongValue);
    });

    test('cells without notes are not mistakes', () {
      final board = Board.fromString(puzzle);
      // A single correct note; everything else unnoted.
      board.getCell(0, 2).addCandidate(4);

      final result = hintGen.generateHint(
        board,
        solution: solution,
        initialBoard: initial,
      );
      expect(result, isA<HintNeedsCandidates>());
    });

    test('correct eliminations are not flagged', () {
      final board = _boardWithCandidates(puzzle);
      final solver = Solver();
      // Apply several real steps' eliminations and placements.
      for (var i = 0; i < 10; i++) {
        final step = solver.nextStep(board);
        if (step == null) break;
        solver.applyStep(board, step);
      }

      final hint = _extractHint(
        hintGen.generateHint(board, solution: solution, initialBoard: initial),
      );
      expect(hint?.step.strategy, isNot(StrategyType.wrongNote));
    });
  });

  group('areCandidatesComplete', () {
    const puzzle =
        '530070000'
        '600195000'
        '098000060'
        '800060003'
        '400803001'
        '700020006'
        '060000280'
        '000419005'
        '000080079';

    test('full candidates are complete', () {
      expect(areCandidatesComplete(_boardWithCandidates(puzzle)), isTrue);
    });

    test('still complete after sound eliminations', () {
      final board = _boardWithCandidates(puzzle);
      final solver = Solver();
      for (var i = 0; i < 15; i++) {
        final step = solver.nextStep(board);
        if (step == null) break;
        solver.applyStep(board, step);
      }
      expect(areCandidatesComplete(board), isTrue);
    });

    test('one jotted mark per cell is not complete', () {
      final board = Board.fromString(puzzle);
      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          final cell = board.getCell(r, c);
          if (cell.isEmpty) cell.addCandidate(1);
        }
      }
      expect(areCandidatesComplete(board), isFalse);
    });

    test('an empty cell without marks is not complete', () {
      final board = _boardWithCandidates(puzzle);
      board.getCell(0, 2).setCandidates(CandidateSet());
      expect(areCandidatesComplete(board), isFalse);
    });
  });
}
