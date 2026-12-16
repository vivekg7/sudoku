import '../../models/board.dart';
import '../../models/cell.dart';
import '../solve_step.dart';
import '../strategy.dart';
import '../strategy_type.dart';
import '../strategy_utils.dart';

/// Alternating Inference Chain (AIC): A chain of alternating strong
/// and weak links between candidates. If the chain starts and ends
/// with strong links on the same candidate, cells seeing both
/// endpoints can have that candidate eliminated.
///
/// This is a generalized version that handles multi-candidate nodes
/// (unlike X-Chains which are single-candidate).
class AIC extends Strategy {
  @override
  SolveStep? apply(Board board) {
    // Build nodes: each (cell, candidate) pair is a node.
    // Strong link: only two places for a candidate in a house.
    // Weak link: two candidates in the same cell.
    final strongLinks = <_Node, Set<_Node>>{};
    final weakLinks = <_Node, Set<_Node>>{};

    // Strong links from conjugate pairs in houses.
    for (var i = 0; i < 9; i++) {
      _addStrongLinks(board.getRow(i), strongLinks);
      _addStrongLinks(board.getColumn(i), strongLinks);
      _addStrongLinks(board.getBox(i), strongLinks);
    }

    // Weak links within cells (bi-value gives strong, otherwise weak).
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled || cell.candidates.length < 2) continue;

        final cands = cell.candidates.toList();
        for (var a = 0; a < cands.length; a++) {
          for (var b = a + 1; b < cands.length; b++) {
            final na = _Node(r, c, cands[a]);
            final nb = _Node(r, c, cands[b]);
            if (cell.candidates.length == 2) {
              // Bi-value: strong link within cell.
              (strongLinks[na] ??= {}).add(nb);
              (strongLinks[nb] ??= {}).add(na);
            }
            // Two candidates of one cell can't both be true, so they are
            // always weakly linked - a strong link may also serve as weak.
            (weakLinks[na] ??= {}).add(nb);
            (weakLinks[nb] ??= {}).add(na);
          }
        }
      }
    }

    // Also add weak links between peers with the same candidate.
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled) continue;
        for (final v in cell.candidates) {
          final node = _Node(r, c, v);
          for (final peer in board.peers(r, c)) {
            if (peer.isFilled || !peer.candidates.contains(v)) continue;
            final peerNode = _Node(peer.row, peer.col, v);
            (weakLinks[node] ??= {}).add(peerNode);
          }
        }
      }
    }

    // BFS for AIC: alternate strong→weak→strong→...
    // Start from strong link, end on strong link.
    // Look for chains where endpoints are the same candidate in
    // different cells → eliminate from cells seeing both.
    for (final start in strongLinks.keys) {
      // A search state is a node plus whether a strong link reached it.
      // `parent` doubles as the visited set and lets us rebuild the chain.
      final origin = (start, false);
      final parent = <(_Node, bool), (_Node, bool)?>{origin: null};
      final depth = <(_Node, bool), int>{origin: 0};
      final queue = <(_Node, bool)>[origin];

      for (var q = 0; q < queue.length; q++) {
        final state = queue[q];
        final (current, reachedByStrong) = state;
        final d = depth[state]!;

        // Reached by a strong link on the start's digit in another cell,
        // with at least three links: one end or the other is that digit.
        if (reachedByStrong &&
            current.value == start.value &&
            (current.row != start.row || current.col != start.col) &&
            d >= 3) {
          final eliminations = <Elimination>[];
          for (var r = 0; r < 9; r++) {
            for (var c = 0; c < 9; c++) {
              if (r == start.row && c == start.col) continue;
              if (r == current.row && c == current.col) continue;
              final cell = board.getCell(r, c);
              if (cell.isFilled || !cell.candidates.contains(start.value)) {
                continue;
              }
              if (isPeer(r, c, start.row, start.col) &&
                  isPeer(r, c, current.row, current.col)) {
                eliminations.add(Elimination(r, c, start.value));
              }
            }
          }

          if (eliminations.isNotEmpty) {
            final chain = <_Node>[];
            for ((_Node, bool)? s = state; s != null; s = parent[s]) {
              chain.add(s.$1);
            }
            final nodes = chain.reversed.toList();
            return SolveStep(
              strategy: StrategyType.alternatingInferenceChain,
              eliminations: eliminations,
              // Every cell on the chain, in order, so hints can show the
              // whole pattern rather than just its two ends.
              involvedCells: {for (final n in nodes) (row: n.row, col: n.col)}
                  .toList(),
              description:
                  'AIC: ${nodes.map((n) => n.name).join(' → ')} '
                  '→ eliminate ${start.value} from cells seeing both ends',
            );
          }
        }

        if (d >= 7) continue; // limit chain length

        // Alternate: after a strong link take a weak one, and vice versa.
        final next = reachedByStrong
            ? weakLinks[current]
            : strongLinks[current];
        for (final n in next ?? const <_Node>{}) {
          final s = (n, !reachedByStrong);
          if (parent.containsKey(s)) continue;
          parent[s] = state;
          depth[s] = d + 1;
          queue.add(s);
        }
      }
    }

    return null;
  }

  void _addStrongLinks(List<Cell> house, Map<_Node, Set<_Node>> graph) {
    for (var v = 1; v <= 9; v++) {
      final cells = house
          .where((c) => c.isEmpty && c.candidates.contains(v))
          .toList();
      if (cells.length != 2) continue;
      final a = _Node(cells[0].row, cells[0].col, v);
      final b = _Node(cells[1].row, cells[1].col, v);
      (graph[a] ??= {}).add(b);
      (graph[b] ??= {}).add(a);
    }
  }
}

class _Node {
  final int row;
  final int col;
  final int value;

  const _Node(this.row, this.col, this.value);

  @override
  bool operator ==(Object other) =>
      other is _Node &&
      row == other.row &&
      col == other.col &&
      value == other.value;

  @override
  int get hashCode => Object.hash(row, col, value);

  String get name => 'R${row + 1}C${col + 1}($value)';
}
