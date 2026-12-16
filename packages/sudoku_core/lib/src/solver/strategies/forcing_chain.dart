import '../../models/board.dart';
import '../solve_step.dart';
import '../strategy.dart';
import '../strategy_type.dart';

typedef _Pos = (int, int);

/// Forcing Chains: Pick a cell with N candidates. Assume each candidate
/// in turn and propagate (naked/hidden singles only). If all assumptions
/// lead to the same conclusion for some other cell, that conclusion is valid.
class ForcingChain extends Strategy {
  @override
  SolveStep? apply(Board board) {
    // Find cells with 2-3 candidates (keep it manageable).
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = board.getCell(r, c);
        if (cell.isFilled) continue;
        if (cell.candidates.length < 2 || cell.candidates.length > 3) continue;

        // For each candidate, propagate and record forced values.
        final outcomes = <int, _Branch>{};

        for (final v in cell.candidates) {
          final branch = _propagate(board, r, c, v);
          if (branch.contradiction != null) {
            // Contradiction! This candidate is impossible → eliminate it.
            return SolveStep(
              strategy: StrategyType.forcingChain,
              eliminations: [Elimination(r, c, v)],
              involvedCells: _cells(
                (r, c),
                [branch.chainTo(branch.contradiction!)],
              ),
              description:
                  'Forcing Chain: assuming $v at R${r + 1}C${c + 1} '
                  'leads to contradiction → eliminate $v',
            );
          }
          outcomes[v] = branch;
        }

        // Check if all branches agree on some cell's value.
        if (outcomes.length < 2) continue;

        final firstOutcome = outcomes.values.first.forced;
        for (final entry in firstOutcome.entries) {
          final pos = entry.key;
          final value = entry.value;

          final allAgree = outcomes.values.every(
            (o) => o.forced.containsKey(pos) && o.forced[pos] == value,
          );

          if (allAgree) {
            final targetCell = board.getCell(pos.$1, pos.$2);
            if (targetCell.isFilled) continue;

            // All branches force the same value.
            return SolveStep(
              strategy: StrategyType.forcingChain,
              placements: [Placement(pos.$1, pos.$2, value)],
              involvedCells: _cells(
                (r, c),
                [
                  for (final o in outcomes.values) o.chainTo({pos}),
                ],
                target: pos,
              ),
              description:
                  'Forcing Chain: all candidates at R${r + 1}C${c + 1} '
                  'force $value at R${pos.$1 + 1}C${pos.$2 + 1}',
            );
          }
        }

        // Check if all branches eliminate a candidate from some cell.
        final firstElims = _getEliminations(board, firstOutcome);
        for (final elim in firstElims) {
          final pos = (elim.row, elim.col);
          final allEliminate = outcomes.values.every((o) {
            // Cell is filled with a different value, or candidate is gone.
            if (o.forced.containsKey(pos)) {
              return o.forced[pos] != elim.value;
            }
            return false;
          });

          if (allEliminate) {
            return SolveStep(
              strategy: StrategyType.forcingChain,
              eliminations: [elim],
              involvedCells: _cells(
                (r, c),
                [
                  for (final o in outcomes.values) o.chainTo({pos}),
                ],
                target: pos,
              ),
              description:
                  'Forcing Chain: all candidates at R${r + 1}C${c + 1} '
                  'eliminate ${elim.value} from '
                  'R${elim.row + 1}C${elim.col + 1}',
            );
          }
        }
      }
    }
    return null;
  }

  /// The pivot, then every cell on the given branch chains without
  /// repeats, then the [target] cell (if any) last.
  List<({int row, int col})> _cells(
    _Pos pivot,
    List<List<_Pos>> chains, {
    _Pos? target,
  }) => {
    pivot,
    for (final chain in chains)
      for (final p in chain)
        if (p != target) p,
    ?target,
  }.map((p) => (row: p.$1, col: p.$2)).toList();

  /// Propagate simple singles from assuming [value] at ([row], [col]),
  /// recording which earlier placements forced each new one.
  _Branch _propagate(Board board, int row, int col, int value) {
    final clone = board.clone();
    final branch = _Branch();

    void place(int r, int c, int v, Set<_Pos> because) {
      clone.getCell(r, c).setValue(v);
      branch.forced[(r, c)] = v;
      branch.because[(r, c)] = because;
      for (final peer in clone.peers(r, c)) {
        if (peer.isEmpty && peer.candidates.contains(v)) {
          peer.removeCandidate(v);
          branch.removedBy[(peer.row, peer.col, v)] = (r, c);
        }
      }
    }

    place(row, col, value, const {});

    // Iterate until no more singles.
    var changed = true;
    while (changed) {
      changed = false;

      for (var r = 0; r < 9; r++) {
        for (var c = 0; c < 9; c++) {
          final cell = clone.getCell(r, c);
          if (cell.isFilled) continue;
          final original = board.getCell(r, c).candidates;

          // Every candidate gone: the cells that removed them clash.
          if (cell.candidates.isEmpty) {
            branch.contradiction = {
              (r, c),
              for (final u in original) ?branch.removedBy[(r, c, u)],
            };
            return branch;
          }

          // Naked single: the other candidates were removed by placements.
          if (cell.candidates.length == 1) {
            final v = cell.candidates.first;
            place(r, c, v, {
              for (final u in original)
                if (u != v) ?branch.removedBy[(r, c, u)],
            });
            changed = true;
            continue;
          }

          // Hidden single in each house.
          for (final v in cell.candidates.toList()) {
            final houses = [
              clone.getRow(r),
              clone.getColumn(c),
              clone.getBox(cell.box),
            ];

            for (final house in houses) {
              final others = house.where(
                (h) =>
                    h.isEmpty &&
                    h.candidates.contains(v) &&
                    !(h.row == r && h.col == c),
              );
              if (others.isEmpty) {
                // v can only go here: every other spot in the house was
                // filled or lost v to a placement in this branch.
                place(r, c, v, {
                  for (final h in house)
                    if (h.row != r || h.col != c)
                      if (branch.forced.containsKey((h.row, h.col)))
                        (h.row, h.col)
                      else
                        ?branch.removedBy[(h.row, h.col, v)],
                });
                changed = true;
                break;
              }
            }
            if (cell.isFilled) break;
          }
        }
      }
    }

    // Check for contradictions.
    if (!clone.isValid) branch.contradiction = branch.forced.keys.toSet();

    return branch;
  }

  List<Elimination> _getEliminations(Board original, Map<_Pos, int> outcome) {
    final elims = <Elimination>[];
    for (final entry in outcome.entries) {
      final (r, c) = entry.key;
      final cell = original.getCell(r, c);
      if (cell.isFilled) continue;
      for (final v in cell.candidates) {
        if (v != entry.value) {
          elims.add(Elimination(r, c, v));
        }
      }
    }
    return elims;
  }
}

/// The result of assuming one candidate and propagating singles.
class _Branch {
  /// Every cell this branch fills, in the order it was filled.
  final Map<_Pos, int> forced = {};

  /// For each filled cell, the earlier filled cells that forced it.
  final Map<_Pos, Set<_Pos>> because = {};

  /// For each (row, col, digit) removed in this branch, the placement
  /// that removed it.
  final Map<(int, int, int), _Pos> removedBy = {};

  /// Cells that clash if this branch is impossible, else `null`.
  Set<_Pos>? contradiction;

  /// The filled cells that lead, step by step, from the assumption to
  /// [targets], in the order they were filled.
  List<_Pos> chainTo(Set<_Pos> targets) {
    final needed = <_Pos>{};
    final stack = [...targets];
    while (stack.isNotEmpty) {
      final p = stack.removeLast();
      if (!needed.add(p)) continue;
      stack.addAll(because[p] ?? const {});
    }
    return [
      for (final p in forced.keys)
        if (needed.contains(p)) p,
      for (final p in targets)
        if (!forced.containsKey(p)) p,
    ];
  }
}
