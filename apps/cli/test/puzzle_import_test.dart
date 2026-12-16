import 'package:cli/src/puzzle_import.dart';
import 'package:sudoku_core/sudoku_core.dart';
import 'package:test/test.dart';

const _givens =
    '530070000600195000098000060800060003400803001700020006060000280000419005000080079';

Matcher _rejected(String message) => throwsA(
  isA<ImportException>().having((e) => e.message, 'message', contains(message)),
);

void main() {
  test('imports a valid puzzle with its solution and solve path', () {
    final puzzle = importPuzzle(_givens);
    expect(puzzle.initialBoard.toFlatString(), _givens);
    expect(puzzle.board.toFlatString(), _givens);
    expect(puzzle.solution.isSolved, isTrue);
    expect(puzzle.solveResult, isNotNull);
    expect(puzzle.isSolved, isFalse);
  });

  test('accepts dots for empty cells and ignores whitespace', () {
    final dotted = _givens.replaceAll('0', '.');
    final spaced = [
      for (var r = 0; r < 9; r++) dotted.substring(r * 9, r * 9 + 9),
    ].join('\n ');
    expect(importPuzzle(spaced).initialBoard.toFlatString(), _givens);
  });

  test('rejects characters other than digits and dots', () {
    expect(
      () => importPuzzle('${_givens.substring(0, 80)}x'),
      _rejected('"x"'),
    );
    expect(
      () => importPuzzle(_givens.replaceFirst('0', '-')),
      _rejected('position 3'),
    );
  });

  test('rejects the wrong number of cells', () {
    expect(() => importPuzzle(_givens.substring(1)), _rejected('has 80'));
    expect(() => importPuzzle('${_givens}0'), _rejected('has 82'));
    expect(() => importPuzzle(''), _rejected('has 0'));
  });

  test('rejects givens that break the rules', () {
    // Two 5s in row 1.
    expect(
      () => importPuzzle('55${_givens.substring(2)}'),
      _rejected('Two 5s in row 1'),
    );
  });

  test('rejects puzzles without a unique solution', () {
    expect(() => importPuzzle('0' * 81), _rejected('more than one solution'));
    // Valid givens, but R1C3 can hold nothing: row 1 has 1,2,3,4 and the
    // column/box supply the rest.
    const unsolvable =
        '120034000000000000000000000005000000006000000007000000008000000009000000000000000';
    expect(() => importPuzzle(unsolvable), _rejected('no solution'));
  });

  test('rejects a grid that is already complete', () {
    final solved = importPuzzle(_givens).solution.toFlatString();
    expect(() => importPuzzle(solved), _rejected('already complete'));
  });

  test('takes its difficulty from the solver', () {
    expect(Difficulty.values, contains(importPuzzle(_givens).difficulty));
  });
}
