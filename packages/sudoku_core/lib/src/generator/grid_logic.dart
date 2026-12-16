/// Fast bitmask routines for the generator's hot paths.
///
/// The generator checks uniqueness after every clue it removes and grades
/// most candidate puzzles, the bulk of which turn out to need only singles.
/// Working on flat 81-cell value lists (row-major, 0 = empty) and digit
/// bitmasks instead of `Board` objects makes these checks microseconds.
library;

/// Number of set bits for every 9-bit digit mask (bit d-1 = digit d).
final List<int> _popCount = List.generate(512, (m) {
  var n = 0;
  for (var x = m; x != 0; x &= x - 1) {
    n++;
  }
  return n;
});

/// Counts the solutions of [cells] (81 values in row-major order, 0 =
/// empty), stopping as soon as [limit] are found.
///
/// Returns 0 for a contradictory grid. [cells] is not modified.
int countSolutions(List<int> cells, {int limit = 2}) {
  final grid = List<int>.of(cells);
  final rows = List<int>.filled(9, 0);
  final cols = List<int>.filled(9, 0);
  final boxes = List<int>.filled(9, 0);
  for (var i = 0; i < 81; i++) {
    final v = grid[i];
    if (v == 0) continue;
    final bit = 1 << (v - 1);
    final r = i ~/ 9, c = i % 9, b = (r ~/ 3) * 3 + c ~/ 3;
    if ((rows[r] | cols[c] | boxes[b]) & bit != 0) return 0;
    rows[r] |= bit;
    cols[c] |= bit;
    boxes[b] |= bit;
  }

  var count = 0;

  void search() {
    // Pick the empty cell with the fewest candidates.
    var best = -1;
    var bestFree = 0;
    var bestCount = 10;
    for (var i = 0; i < 81; i++) {
      if (grid[i] != 0) continue;
      final r = i ~/ 9, c = i % 9;
      final free = ~(rows[r] | cols[c] | boxes[(r ~/ 3) * 3 + c ~/ 3]) & 0x1FF;
      final n = _popCount[free];
      if (n < bestCount) {
        if (n == 0) return; // dead end
        best = i;
        bestFree = free;
        bestCount = n;
        if (n == 1) break;
      }
    }
    if (best < 0) {
      count++;
      return;
    }

    final r = best ~/ 9, c = best % 9, b = (r ~/ 3) * 3 + c ~/ 3;
    for (var free = bestFree; free != 0; free &= free - 1) {
      final bit = free & -free;
      rows[r] |= bit;
      cols[c] |= bit;
      boxes[b] |= bit;
      grid[best] = bit.bitLength;
      search();
      rows[r] &= ~bit;
      cols[c] &= ~bit;
      boxes[b] &= ~bit;
      grid[best] = 0;
      if (count >= limit) return;
    }
  }

  search();
  return count;
}

/// Whether naked and hidden singles alone solve [cells] - i.e. whether the
/// puzzle is Beginner-tier. Order doesn't matter: singles only ever add
/// information, so any order reaches the same fixpoint as the step solver.
///
/// [cells] is not modified.
bool solvesWithSingles(List<int> cells) {
  final grid = List<int>.of(cells);
  final rows = List<int>.filled(9, 0);
  final cols = List<int>.filled(9, 0);
  final boxes = List<int>.filled(9, 0);
  var empty = 0;
  for (var i = 0; i < 81; i++) {
    final v = grid[i];
    if (v == 0) {
      empty++;
      continue;
    }
    final bit = 1 << (v - 1);
    final r = i ~/ 9, c = i % 9;
    rows[r] |= bit;
    cols[c] |= bit;
    boxes[(r ~/ 3) * 3 + c ~/ 3] |= bit;
  }

  int candidates(int i) {
    final r = i ~/ 9, c = i % 9;
    return ~(rows[r] | cols[c] | boxes[(r ~/ 3) * 3 + c ~/ 3]) & 0x1FF;
  }

  void place(int i, int bit) {
    final r = i ~/ 9, c = i % 9;
    grid[i] = bit.bitLength;
    rows[r] |= bit;
    cols[c] |= bit;
    boxes[(r ~/ 3) * 3 + c ~/ 3] |= bit;
    empty--;
  }

  while (empty > 0) {
    var progress = false;

    // Naked singles.
    for (var i = 0; i < 81; i++) {
      if (grid[i] != 0) continue;
      final cand = candidates(i);
      if (cand == 0) return false; // contradiction
      if (cand & (cand - 1) == 0) {
        place(i, cand);
        progress = true;
      }
    }

    // Hidden singles: a digit with exactly one possible cell in a house.
    for (final house in _houses) {
      var once = 0, twice = 0, placed = 0;
      for (final i in house) {
        if (grid[i] != 0) {
          placed |= 1 << (grid[i] - 1);
          continue;
        }
        final cand = candidates(i);
        twice |= once & cand;
        once |= cand;
      }
      var unique = once & ~twice & ~placed;
      for (; unique != 0; unique &= unique - 1) {
        final bit = unique & -unique;
        for (final i in house) {
          if (grid[i] == 0 && candidates(i) & bit != 0) {
            place(i, bit);
            progress = true;
            break;
          }
        }
      }
    }

    if (!progress) return false;
  }
  return true;
}

/// The 27 houses (rows, columns, boxes) as lists of cell indices.
final List<List<int>> _houses = [
  for (var r = 0; r < 9; r++) [for (var c = 0; c < 9; c++) r * 9 + c],
  for (var c = 0; c < 9; c++) [for (var r = 0; r < 9; r++) r * 9 + c],
  for (var b = 0; b < 9; b++)
    [
      for (var k = 0; k < 9; k++)
        ((b ~/ 3) * 3 + k ~/ 3) * 9 + (b % 3) * 3 + k % 3,
    ],
];
