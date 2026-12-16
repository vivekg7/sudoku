import '../../models/board.dart';
import '../../models/cell.dart';
import '../solve_step.dart';
import '../strategy.dart';
import '../strategy_type.dart';
import '../strategy_utils.dart';

/// Simple Coloring (Singles Chains): for one digit, link the cells of every
/// house where the digit fits in exactly two places (conjugate pairs) and
/// colour each connected chain with two alternating colours. In each chain
/// exactly one colour holds the digit.
///
/// - **Colour wrap**: if two cells of the same colour see each other, that
///   colour can't be the true one, so the digit is removed from every cell
///   of that colour.
/// - **Colour trap**: a cell outside the chain that sees one cell of each
///   colour can't hold the digit, whichever colour is true.
class SimpleColoring extends Strategy {
  @override
  SolveStep? apply(Board board) {
    for (var v = 1; v <= 9; v++) {
      final graph = <_CellPos, Set<_CellPos>>{};
      for (var i = 0; i < 9; i++) {
        _addConjugatePair(board.getRow(i), v, graph);
        _addConjugatePair(board.getColumn(i), v, graph);
        _addConjugatePair(board.getBox(i), v, graph);
      }
      if (graph.isEmpty) continue;

      final seen = <_CellPos>{};
      for (final start in graph.keys) {
        if (!seen.add(start)) continue;

        // Colour this chain by BFS: neighbours get the opposite colour.
        final colour = <_CellPos, int>{start: 0};
        final queue = [start];
        for (var q = 0; q < queue.length; q++) {
          final current = queue[q];
          for (final next in graph[current]!) {
            if (colour.containsKey(next)) continue;
            colour[next] = 1 - colour[current]!;
            seen.add(next);
            queue.add(next);
          }
        }

        final chain = queue;
        final step =
            _colourWrap(v, chain, colour) ??
            _colourTrap(board, v, chain, colour);
        if (step != null) return step;
      }
    }
    return null;
  }

  /// Two same-coloured cells in one house: that colour is false.
  SolveStep? _colourWrap(
    int v,
    List<_CellPos> chain,
    Map<_CellPos, int> colour,
  ) {
    bool wraps(int k) {
      final cells = chain.where((p) => colour[p] == k).toList();
      for (var i = 0; i < cells.length; i++) {
        for (var j = i + 1; j < cells.length; j++) {
          if (isPeer(cells[i].row, cells[i].col, cells[j].row, cells[j].col)) {
            return true;
          }
        }
      }
      return false;
    }

    final wrap0 = wraps(0);
    final wrap1 = wraps(1);
    // Both colours wrapping means the candidates are already contradictory
    // (only possible after a wrong elimination); claim nothing.
    if (wrap0 == wrap1) return null;
    final falseColour = wrap0 ? 0 : 1;

    return SolveStep(
      strategy: StrategyType.simpleColoring,
      eliminations: [
        for (final p in chain)
          if (colour[p] == falseColour) Elimination(p.row, p.col, v),
      ],
      involvedCells: [for (final p in chain) (row: p.row, col: p.col)],
      description:
          'Simple Coloring (color wrap): two cells of the same color '
          'see each other, so that color can\'t be $v - eliminate $v '
          'from every cell of that color',
    );
  }

  /// A cell outside the chain that sees both colours can't be the digit.
  SolveStep? _colourTrap(
    Board board,
    int v,
    List<_CellPos> chain,
    Map<_CellPos, int> colour,
  ) {
    final eliminations = <Elimination>[];
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled || !cell.candidates.contains(v)) continue;
        // Cells coloured by a *different* chain are fair game; only this
        // chain's own cells are excluded.
        if (colour.containsKey(_CellPos(r, c))) continue;

        var sees0 = false;
        var sees1 = false;
        for (final p in chain) {
          if (!isPeer(r, c, p.row, p.col)) continue;
          if (colour[p] == 0) {
            sees0 = true;
          } else {
            sees1 = true;
          }
        }
        if (sees0 && sees1) eliminations.add(Elimination(r, c, v));
      }
    }
    if (eliminations.isEmpty) return null;

    return SolveStep(
      strategy: StrategyType.simpleColoring,
      eliminations: eliminations,
      involvedCells: [for (final p in chain) (row: p.row, col: p.col)],
      description:
          'Simple Coloring (sees both colors): one color must be $v, '
          'so a cell seeing both colors can\'t be $v',
    );
  }

  void _addConjugatePair(
    List<Cell> house,
    int v,
    Map<_CellPos, Set<_CellPos>> graph,
  ) {
    final cells = house
        .where((c) => c.isEmpty && c.candidates.contains(v))
        .toList();
    if (cells.length != 2) return;

    final a = _CellPos(cells[0].row, cells[0].col);
    final b = _CellPos(cells[1].row, cells[1].col);
    (graph[a] ??= {}).add(b);
    (graph[b] ??= {}).add(a);
  }
}

class _CellPos {
  final int row;
  final int col;

  const _CellPos(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      other is _CellPos && row == other.row && col == other.col;

  @override
  int get hashCode => Object.hash(row, col);
}
