import '../../models/board.dart';
import '../../models/candidate_set.dart';
import '../../models/cell.dart';
import '../solve_step.dart';
import '../strategy.dart';
import '../strategy_type.dart';
import '../strategy_utils.dart';

/// Sue de Coq: where a box and a line (row or column) cross, take 2 or 3
/// unsolved intersection cells C whose candidates V number at least |C|+2.
/// Find an almost locked set A (n cells, n+1 candidates) in the rest of the
/// line and one, B, in the rest of the box, such that:
///
/// - A and B share no candidate, and
/// - the cells C, A and B together hold exactly as many candidates as
///   there are cells.
///
/// C and A all lie in the line, C and B all lie in the box, and A and B
/// share no digit, so every cell of C, A and B holds a different digit -
/// and with as many digits as cells, each digit is used exactly once.
/// A digit that can't go in B (A's digits, and V's digits outside B) is
/// therefore placed in C or A, inside the line: it is removed from the
/// rest of the line. Likewise B's digits and V's digits outside A stay in
/// the box and are removed from the rest of the box.
class SueDeCoq extends Strategy {
  /// Largest almost locked set searched for on each side.
  static const _maxAlsSize = 4;

  @override
  SolveStep? apply(Board board) {
    for (var box = 0; box < 9; box++) {
      final boxCells = board.getBox(box);
      final startRow = (box ~/ 3) * 3;
      final startCol = (box % 3) * 3;
      for (var i = 0; i < 3; i++) {
        final step =
            _check(board, boxCells, board.getRow(startRow + i), box, true) ??
            _check(board, boxCells, board.getColumn(startCol + i), box, false);
        if (step != null) return step;
      }
    }
    return null;
  }

  SolveStep? _check(
    Board board,
    List<Cell> boxCells,
    List<Cell> line,
    int box,
    bool isRow,
  ) {
    bool open(Cell c) => c.isEmpty && c.candidates.isNotEmpty;
    final inter = [
      for (final c in line)
        if (c.box == box && open(c)) c,
    ];
    if (inter.length < 2) return null;

    final lineRest = [
      for (final c in line)
        if (c.box != box && open(c)) c,
    ];
    final boxRest = [
      for (final c in boxCells)
        if (!line.contains(c) && open(c)) c,
    ];
    final lineAls = _almostLockedSets(lineRest);
    final boxAls = _almostLockedSets(boxRest);
    if (lineAls.isEmpty || boxAls.isEmpty) return null;

    for (var size = 2; size <= inter.length; size++) {
      for (final core in combinations(inter, size)) {
        final v = _union(core);
        if (_count(v) < size + 2) continue;

        for (final a in lineAls) {
          for (final b in boxAls) {
            if (a.digits & b.digits != 0) continue;
            final cellCount = size + a.cells.length + b.cells.length;
            if (_count(v | a.digits | b.digits) != cellCount) continue;

            final lineDigits = a.digits | (v & ~b.digits);
            final boxDigits = b.digits | (v & ~a.digits);
            final eliminations = <Elimination>{
              ..._eliminate(line, [...core, ...a.cells], lineDigits),
              ..._eliminate(boxCells, [...core, ...b.cells], boxDigits),
            }.toList();
            if (eliminations.isEmpty) continue;

            final lineName = isRow
                ? 'row ${line.first.row + 1}'
                : 'column ${line.first.col + 1}';
            return SolveStep(
              strategy: StrategyType.sueDeCoq,
              eliminations: eliminations,
              involvedCells: [
                for (final c in [...core, ...a.cells, ...b.cells])
                  (row: c.row, col: c.col),
              ],
              description:
                  'Sue de Coq: ${_names(core)} (box ${box + 1} ∩ '
                  '$lineName) hold ${_digits(v)}; with ${_names(a.cells)} '
                  '${_digits(a.digits)} in $lineName and '
                  '${_names(b.cells)} ${_digits(b.digits)} in the box, '
                  '${_digits(lineDigits)} stay in $lineName and '
                  '${_digits(boxDigits)} stay in box ${box + 1}',
            );
          }
        }
      }
    }
    return null;
  }

  /// Eliminations of [digits] from the open cells of [house] outside
  /// [keep].
  Iterable<Elimination> _eliminate(
    List<Cell> house,
    List<Cell> keep,
    int digits,
  ) sync* {
    for (final c in house) {
      if (c.isFilled || keep.contains(c)) continue;
      final hit = c.candidates.bits & digits;
      if (hit == 0) continue;
      for (final d in CandidateSet(hit)) {
        yield Elimination(c.row, c.col, d);
      }
    }
  }

  /// Every group of up to [_maxAlsSize] cells holding exactly one more
  /// candidate than it has cells.
  List<_Als> _almostLockedSets(List<Cell> cells) => [
    for (var size = 1; size <= _maxAlsSize && size <= cells.length; size++)
      for (final group in combinations(cells, size))
        if (_count(_union(group)) == size + 1) _Als(group, _union(group)),
  ];

  static int _union(List<Cell> cells) {
    var bits = 0;
    for (final c in cells) {
      bits |= c.candidates.bits;
    }
    return bits;
  }

  static int _count(int bits) => CandidateSet(bits).length;

  static String _digits(int bits) => '{${CandidateSet(bits).join(',')}}';

  static String _names(List<Cell> cells) =>
      cells.map((c) => 'R${c.row + 1}C${c.col + 1}').join(',');
}

class _Als {
  final List<Cell> cells;
  final int digits;

  const _Als(this.cells, this.digits);
}
