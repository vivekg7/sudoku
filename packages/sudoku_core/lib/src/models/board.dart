import 'cell.dart';

/// A 9x9 Sudoku board.
class Board {
  final List<List<Cell>> _grid;

  /// Pre-computed peer indices for each cell.
  /// `_peerIndices[r][c]` is a list of (row, col) pairs for all 20 peers.
  /// Computed once - grid geometry never changes.
  static final List<List<List<(int, int)>>> _peerIndices = _buildPeerIndices();

  static List<List<List<(int, int)>>> _buildPeerIndices() {
    return List.generate(9, (r) {
      return List.generate(9, (c) {
        final peers = <(int, int)>{};
        // Same row.
        for (var cc = 0; cc < 9; cc++) {
          if (cc != c) peers.add((r, cc));
        }
        // Same column.
        for (var rr = 0; rr < 9; rr++) {
          if (rr != r) peers.add((rr, c));
        }
        // Same box.
        final br = (r ~/ 3) * 3;
        final bc = (c ~/ 3) * 3;
        for (var rr = br; rr < br + 3; rr++) {
          for (var cc = bc; cc < bc + 3; cc++) {
            if (rr != r || cc != c) peers.add((rr, cc));
          }
        }
        return peers.toList();
      });
    });
  }

  Board._(this._grid);

  /// Creates an empty board.
  factory Board.empty() {
    final grid = List.generate(
      9,
      (r) => List.generate(9, (c) => Cell(row: r, col: c)),
    );
    return Board._(grid);
  }

  /// Creates a board from a 2D list of ints (0 = empty).
  /// Non-zero values become givens.
  factory Board.fromValues(List<List<int>> values) {
    assert(values.length == 9 && values.every((r) => r.length == 9));
    final grid = List.generate(9, (r) {
      return List.generate(9, (c) {
        final v = values[r][c];
        return Cell(row: r, col: c, value: v, isGiven: v != 0);
      });
    });
    return Board._(grid);
  }

  /// Creates a board from an 81-character string (row-major, '0' or '.' for
  /// empty).
  ///
  /// Throws a [FormatException] if [s] is not exactly 81 characters of
  /// `1`-`9`, `0` or `.`. The check is a real exception rather than an
  /// assert because strings reach this from outside the app (scanned QR
  /// codes, pasted text), and release builds strip asserts.
  factory Board.fromString(String s) {
    final values = _parseValues(s);
    if (values == null) {
      throw FormatException(
        'Expected 81 characters of 1-9, 0 or "." (got ${s.length}).',
        s,
      );
    }
    return Board.fromValues(values);
  }

  /// Like [Board.fromString], but returns `null` instead of throwing when
  /// [s] is not a well-formed 81-character board string.
  ///
  /// Only the format is checked: a board with rule violations (two equal
  /// digits in a house) still parses; see [isValid].
  static Board? tryParse(String s) {
    final values = _parseValues(s);
    return values == null ? null : Board.fromValues(values);
  }

  static List<List<int>>? _parseValues(String s) {
    if (s.length != 81) return null;
    final values = List.generate(9, (_) => List.filled(9, 0));
    for (var i = 0; i < 81; i++) {
      if (s[i] == '.') continue;
      final digit = s.codeUnitAt(i) - 0x30; // '0'
      if (digit < 0 || digit > 9) return null;
      values[i ~/ 9][i % 9] = digit;
    }
    return values;
  }

  Cell getCell(int row, int col) => _grid[row][col];

  List<Cell> getRow(int row) => List.unmodifiable(_grid[row]);

  List<Cell> getColumn(int col) =>
      List.unmodifiable(List.generate(9, (r) => _grid[r][col]));

  List<Cell> getBox(int box) {
    final startRow = (box ~/ 3) * 3;
    final startCol = (box % 3) * 3;
    return List.unmodifiable([
      for (var r = startRow; r < startRow + 3; r++)
        for (var c = startCol; c < startCol + 3; c++) _grid[r][c],
    ]);
  }

  /// Returns all cells that share a row, column, or box with the given cell
  /// (excluding the cell itself). Uses a pre-computed index table - no
  /// allocation on each call beyond the returned list.
  List<Cell> peers(int row, int col) {
    final indices = _peerIndices[row][col];
    return [for (final (r, c) in indices) _grid[r][c]];
  }

  /// Removes [value] from the candidates of every empty cell on the board.
  /// Returns the list of (row, col, value) that were actually removed,
  /// so they can be restored on undo.
  List<(int, int, int)> removeCandidateEverywhere(int value) {
    final removed = <(int, int, int)>[];
    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = _grid[r][c];
        if (cell.isEmpty && cell.candidates.contains(value)) {
          cell.removeCandidate(value);
          removed.add((r, c, value));
        }
      }
    }
    return removed;
  }

  /// Removes [value] from the candidates of every peer of (row, col)
  /// that is still empty. Returns the list of (row, col, value) that
  /// were actually removed, so they can be restored on undo.
  List<(int, int, int)> removeCandidateFromPeers(int row, int col, int value) {
    final removed = <(int, int, int)>[];
    for (final peer in peers(row, col)) {
      if (peer.isEmpty && peer.candidates.contains(value)) {
        peer.removeCandidate(value);
        removed.add((peer.row, peer.col, value));
      }
    }
    return removed;
  }

  /// Whether the board has no rule violations (no duplicate values in any
  /// row, column, or box). Empty cells are ignored.
  bool get isValid {
    for (var i = 0; i < 9; i++) {
      if (_hasDuplicates(getRow(i))) return false;
      if (_hasDuplicates(getColumn(i))) return false;
      if (_hasDuplicates(getBox(i))) return false;
    }
    return true;
  }

  /// Whether every cell is filled and the board is valid.
  bool get isSolved =>
      isValid && _grid.every((row) => row.every((c) => c.isFilled));

  /// Returns a flat 81-character string representation (row-major).
  String toFlatString() => _grid
      .expand((row) => row)
      .map((c) => c.isEmpty ? '0' : '${c.value}')
      .join();

  /// Returns a flat list of 81 candidate bitmasks (row-major).
  List<int> toCandidateBits() =>
      _grid.expand((row) => row).map((c) => c.candidates.bits).toList();

  /// Returns a 2D list of int values.
  List<List<int>> toValues() =>
      List.generate(9, (r) => List.generate(9, (c) => _grid[r][c].value));

  Board clone() {
    final grid = List.generate(
      9,
      (r) => List.generate(9, (c) => _grid[r][c].clone()),
    );
    return Board._(grid);
  }

  static bool _hasDuplicates(List<Cell> cells) {
    final seen = <int>{};
    for (final cell in cells) {
      if (cell.isEmpty) continue;
      if (!seen.add(cell.value)) return true;
    }
    return false;
  }

  @override
  String toString() {
    final buf = StringBuffer();
    for (var r = 0; r < 9; r++) {
      if (r > 0 && r % 3 == 0) buf.writeln('------+-------+------');
      for (var c = 0; c < 9; c++) {
        if (c > 0 && c % 3 == 0) buf.write('| ');
        buf.write('${_grid[r][c]} ');
      }
      buf.writeln();
    }
    return buf.toString();
  }
}
