import '../../models/board.dart';
import '../solve_step.dart';
import '../strategy.dart';
import '../strategy_type.dart';
import '../strategy_utils.dart';

/// X-Chain: a chain of cells for a single digit whose links alternate
/// between strong and weak, starting and ending with a strong link.
///
/// - A *strong* link joins the only two cells of a house that can hold the
///   digit (a conjugate pair): if one is not the digit, the other is.
/// - A *weak* link joins any two cells that share a house: if one is the
///   digit, the other is not.
///
/// Reading the chain from one end: if the first cell is not the digit, the
/// strong link makes the next cell the digit, the weak link then rules out
/// the cell after it, and so on until the last strong link makes the far
/// end the digit. So at least one endpoint holds the digit, and any cell
/// that sees both endpoints cannot.
///
/// The shortest chain (three links) covers the patterns sometimes taught
/// separately as Skyscraper, 2-String Kite and Turbot Fish.
class XChain extends Strategy {
  @override
  SolveStep? apply(Board board) {
    _Chain? best;

    for (var v = 1; v <= 9; v++) {
      // Cells (as 0..80 indices) that still have v as a candidate.
      final cells = <int>[
        for (var i = 0; i < 81; i++)
          if (board.getCell(i ~/ 9, i % 9).isEmpty &&
              board.getCell(i ~/ 9, i % 9).candidates.contains(v))
            i,
      ];
      if (cells.length < 4) continue;

      final strong = _strongLinks(board, v);
      // Two strong links need at least four distinct cells.
      if (strong.length < 4) continue;

      final weak = <int, List<int>>{
        for (final a in cells)
          a: [
            for (final b in cells)
              if (isPeer(a ~/ 9, a % 9, b ~/ 9, b % 9)) b,
          ],
      };

      for (final start in strong.keys) {
        final chain = _shortestChainFrom(
          start,
          v,
          cells,
          strong,
          weak,
          maxLinks: best == null ? null : best.path.length - 2,
        );
        if (chain != null) best = chain;
      }
    }

    if (best == null) return null;

    final path = best.path;
    final v = best.value;
    final route = path.map(_name).join(' → ');
    final links = path.length - 1;
    return SolveStep(
      strategy: StrategyType.xChain,
      eliminations: [
        for (final i in best.targets) Elimination(i ~/ 9, i % 9, v),
      ],
      involvedCells: [for (final i in path) (row: i ~/ 9, col: i % 9)],
      description:
          'X-Chain on $v: $route ($links links). One end must be $v, '
          'so cells seeing both ends cannot be $v',
    );
  }

  /// Breadth-first search for the shortest alternating chain that starts at
  /// [start] with a strong link and ends with a strong link at a cell other
  /// than [start], and that eliminates at least one candidate.
  ///
  /// Returns `null` if none exists with at most [maxLinks] links.
  _Chain? _shortestChainFrom(
    int start,
    int v,
    List<int> cells,
    Map<int, Set<int>> strong,
    Map<int, List<int>> weak, {
    int? maxLinks,
  }) {
    // A search state is a cell plus the kind of link used to reach it,
    // encoded as cell * 2 + (reachedByStrong ? 1 : 0).
    final parent = <int, int>{};
    var frontier = <int>[];
    for (final next in strong[start]!) {
      final state = next * 2 + 1;
      parent[state] = -1;
      frontier.add(state);
    }

    for (var links = 1; frontier.isNotEmpty; links++) {
      if (maxLinks != null && links > maxLinks) return null;

      for (final state in frontier) {
        final node = state ~/ 2;
        final byStrong = state.isOdd;
        if (!byStrong || links < 3) continue;

        final path = _path(start, state, parent);
        if (path == null) continue; // revisits a cell - not a clean chain

        final targets = [
          for (final i in cells)
            if (i != start &&
                i != node &&
                isPeer(i ~/ 9, i % 9, start ~/ 9, start % 9) &&
                isPeer(i ~/ 9, i % 9, node ~/ 9, node % 9))
              i,
        ];
        if (targets.isNotEmpty) return _Chain(v, path, targets);
      }

      final next = <int>[];
      for (final state in frontier) {
        final node = state ~/ 2;
        final byStrong = state.isOdd;
        // Links must alternate: after a strong link take a weak one, and
        // after a weak link take a strong one.
        final neighbours = byStrong ? weak[node]! : strong[node] ?? const {};
        for (final m in neighbours) {
          if (m == start) continue;
          final s = m * 2 + (byStrong ? 0 : 1);
          if (parent.containsKey(s)) continue;
          parent[s] = state;
          next.add(s);
        }
      }
      frontier = next;
    }
    return null;
  }

  /// Rebuilds the cell sequence from [start] to [state], or returns `null`
  /// if the route visits a cell twice.
  List<int>? _path(int start, int state, Map<int, int> parent) {
    final path = <int>[];
    for (var s = state; s != -1; s = parent[s]!) {
      path.add(s ~/ 2);
    }
    path.add(start);
    if (path.toSet().length != path.length) return null;
    return path.reversed.toList();
  }

  /// Conjugate pairs for [v]: houses where v fits in exactly two cells.
  Map<int, Set<int>> _strongLinks(Board board, int v) {
    final graph = <int, Set<int>>{};
    for (var i = 0; i < 9; i++) {
      for (final house in [
        board.getRow(i),
        board.getColumn(i),
        board.getBox(i),
      ]) {
        final spots = [
          for (final c in house)
            if (c.isEmpty && c.candidates.contains(v)) c.row * 9 + c.col,
        ];
        if (spots.length != 2) continue;
        (graph[spots[0]] ??= {}).add(spots[1]);
        (graph[spots[1]] ??= {}).add(spots[0]);
      }
    }
    return graph;
  }

  static String _name(int i) => 'R${i ~/ 9 + 1}C${i % 9 + 1}';
}

class _Chain {
  final int value;
  final List<int> path;
  final List<int> targets;

  const _Chain(this.value, this.path, this.targets);
}
