import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

import 'strategy_test_helper.dart';

bool _sharesHouse(({int row, int col}) a, ({int row, int col}) b) =>
    a.row == b.row ||
    a.col == b.col ||
    (a.row ~/ 3 == b.row ~/ 3 && a.col ~/ 3 == b.col ~/ 3);

/// Whether [a] and [b] are the only two cells holding [v] in a house they
/// share.
bool _isStrongLink(
  Board board,
  int v,
  ({int row, int col}) a,
  ({int row, int col}) b,
) {
  final houses = <List<Cell>>[
    if (a.row == b.row) board.getRow(a.row),
    if (a.col == b.col) board.getColumn(a.col),
    if (a.row ~/ 3 == b.row ~/ 3 && a.col ~/ 3 == b.col ~/ 3)
      board.getBox((a.row ~/ 3) * 3 + a.col ~/ 3),
  ];
  return houses.any(
    (h) => h.where((c) => c.isEmpty && c.candidates.contains(v)).length == 2,
  );
}

/// Checks that [step] reports a real X-Chain on [v]: the involved cells
/// form a chain whose links alternate strong/weak, starting and ending
/// strong, and every elimination sees both ends.
void _expectValidChain(Board board, SolveStep step, int v) {
  final path = step.involvedCells;
  expect(path.length, greaterThanOrEqualTo(4));
  expect(path.length.isEven, isTrue, reason: 'odd number of links');
  expect(path.toSet().length, path.length, reason: 'chain revisits a cell');
  for (final p in path) {
    expect(board.getCell(p.row, p.col).candidates.contains(v), isTrue);
  }
  for (var i = 0; i + 1 < path.length; i++) {
    if (i.isEven) {
      expect(
        _isStrongLink(board, v, path[i], path[i + 1]),
        isTrue,
        reason: 'link $i should be strong',
      );
    } else {
      expect(
        _sharesHouse(path[i], path[i + 1]),
        isTrue,
        reason: 'link $i should be weak',
      );
    }
  }
  for (final e in step.eliminations) {
    expect(e.value, v);
    final cell = (row: e.row, col: e.col);
    expect(cell, isNot(path.first));
    expect(cell, isNot(path.last));
    expect(_sharesHouse(cell, path.first), isTrue);
    expect(_sharesHouse(cell, path.last), isTrue);
  }
}

void main() {
  final strategy = XChain();

  group('X-Chain', () {
    test('three strong links: one end must hold the digit', () {
      // Candidate 2: row 1 {R1C2, R1C8}, column 8 {R1C8, R6C8} and row 6
      // {R6C8, R6C3} are conjugate pairs. R1C2 = R1C8 - R6C8 = R6C3, so
      // R1C2 or R6C3 is 2 and R4C2 (sees both) can't be.
      final board = Board.empty();
      board.getCell(0, 1).setCandidates(CandidateSet.of([2, 5, 8]));
      board.getCell(0, 7).setCandidates(CandidateSet.of([2, 4, 9]));
      board.getCell(5, 7).setCandidates(CandidateSet.of([2, 3, 6]));
      board.getCell(5, 2).setCandidates(CandidateSet.of([1, 2, 7]));
      board.getCell(6, 1).setCandidates(CandidateSet.of([2, 3, 8]));
      board.getCell(4, 0).setCandidates(CandidateSet.of([2, 6, 9]));
      board.getCell(3, 1).setCandidates(CandidateSet.of([2, 6, 9]));

      final step = strategy.apply(board);
      expect(step, isNotNull);
      expect(step!.strategy, StrategyType.xChain);
      expect(step.eliminations, contains(const Elimination(3, 1, 2)));
      _expectValidChain(board, step, 2);
    });

    test('uses a weak link between two conjugate pairs (skyscraper)', () {
      // Candidate 7: columns 1 and 5 each hold it twice. The bases R7C1 and
      // R7C5 share row 7 (a weak link: row 7 has a third 7 at R7C9).
      // R1C1 = R7C1 - R7C5 = R2C5, so R1C1 or R2C5 is 7.
      final board = Board.empty();
      void put(int r, int c) =>
          board.getCell(r, c).setCandidates(CandidateSet.of([7]));
      put(0, 0);
      put(6, 0);
      put(6, 4);
      put(1, 4);
      put(6, 8);
      // Targets: R1C4 sees R1C1 (row 1) and R2C5 (box 2); R2C2 sees R1C1
      // (box 1) and R2C5 (row 2).
      put(0, 3); // R1C4: row 1 with R1C1, box 2 with R2C5
      put(1, 1); // R2C2
      // Extra 7s so rows 1/2 and boxes 1/2 are not conjugate pairs.
      put(0, 7);
      put(1, 8);
      put(2, 2);
      put(2, 5);

      final step = strategy.apply(board);
      expect(step, isNotNull);
      _expectValidChain(board, step!, 7);
      expect(
        step.eliminations.toSet(),
        containsAll(const [Elimination(0, 3, 7), Elimination(1, 1, 7)]),
      );
    });

    test('does not eliminate on an even number of strong links', () {
      // Regression: the old search treated any even-length run of conjugate
      // pairs as a chain. R1C1 = R9C1 = R9C8 = R4C8 = R4C3 has four strong
      // links, so R1C1 and R4C3 share a colour and can both be false; the
      // old code still removed 4 from R1C3. Here colour logic actually
      // forces R1C3 = 4 (R4C3 and R7C3 share a colour and a column).
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([4, 1]));
      board.getCell(8, 0).setCandidates(CandidateSet.of([4, 2]));
      board.getCell(8, 7).setCandidates(CandidateSet.of([4, 3]));
      board.getCell(3, 7).setCandidates(CandidateSet.of([4, 5]));
      board.getCell(3, 2).setCandidates(CandidateSet.of([4, 6]));
      board.getCell(0, 2).setCandidates(CandidateSet.of([4, 9]));
      board.getCell(0, 5).setCandidates(CandidateSet.of([4, 8]));
      board.getCell(6, 2).setCandidates(CandidateSet.of([4, 7]));

      final step = strategy.apply(board);
      if (step != null) {
        expect(step.eliminations, isNot(contains(const Elimination(0, 2, 4))));
        _expectValidChain(board, step, 4);
      }
    });

    test('real puzzle state where the old search removed the solution', () {
      // Captured from a generated puzzle: the old X-Chain removed 9 from
      // R6C2, which is the solution digit there.
      const solution =
          '459682371132947568678531492294763185781459236'
          '365218749946325817827194653513876924';
      final board = boardFromState(
        '459082301132940508678531400200063005780000030'
            '305208040000300010027000653513000904',
        '67 67 67 67 29 29 49 14 147 178 89 146 14 159 459 12 269 69 179 '
            '17 679 89 46 46 259 59 278 7 89 148 19 49 678 27 67 28',
      );

      final step = strategy.apply(board);
      if (step != null) {
        expectConsistentWith(step, solution);
        _expectValidChain(board, step, step.eliminations.first.value);
      }
    });

    test('returns null with insufficient conjugate pairs', () {
      final board = Board.empty();
      board.getCell(0, 0).setCandidates(CandidateSet.of([4, 1]));
      board.getCell(0, 3).setCandidates(CandidateSet.of([4, 2]));

      final step = strategy.apply(board);
      expect(step, isNull);
    });
  });
}
