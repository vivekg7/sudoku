import '../models/board.dart';
import '../models/candidate_set.dart';
import '../models/cell.dart';

/// Returns `true` if the board's pencil marks form a full candidate grid,
/// as opposed to a few scattered notes.
///
/// Complete means every empty cell has at least one mark, and in every
/// house each digit not yet placed is marked in at least one of its empty
/// cells. Sound eliminations never break the second rule - a digit always
/// stays marked where it truly goes - but a board with one jotted mark per
/// cell almost always does. Checking only the first rule treated such a
/// board as fully noted.
bool areCandidatesComplete(Board board) {
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      final cell = board.getCell(r, c);
      if (cell.isEmpty && cell.candidates.isEmpty) return false;
    }
  }

  bool houseComplete(List<Cell> house) {
    var placed = 0, marked = 0;
    for (final cell in house) {
      if (cell.isFilled) {
        placed |= 1 << cell.value;
      } else {
        marked |= cell.candidates.bits;
      }
    }
    // Bits 1-9 (0x3FE) must each be placed or marked somewhere.
    return (placed | marked) & 0x3FE == 0x3FE;
  }

  for (var i = 0; i < 9; i++) {
    if (!houseComplete(board.getRow(i)) ||
        !houseComplete(board.getColumn(i)) ||
        !houseComplete(board.getBox(i))) {
      return false;
    }
  }
  return true;
}

/// Fills in candidates for all empty cells based on current board state.
/// A candidate is valid if no peer has that value.
void computeCandidates(Board board) {
  for (var r = 0; r < 9; r++) {
    for (var c = 0; c < 9; c++) {
      final cell = board.getCell(r, c);
      if (cell.isFilled) continue;

      // Build a bitmask of values used by peers.
      var usedBits = 0;
      for (final peer in board.peers(r, c)) {
        if (peer.isFilled) usedBits |= 1 << peer.value;
      }

      // Candidates = all digits 1-9 not in usedBits.
      // Bits 1-9 all set = 0x3FE.
      final candidateBits = 0x3FE & ~usedBits;
      cell.setCandidates(CandidateSet(candidateBits));
    }
  }
}
