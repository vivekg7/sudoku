import 'candidate_set.dart';
import 'puzzle.dart';

/// The type of action a move represents.
enum MoveType {
  setValue,
  clearValue,
  addCandidate,
  removeCandidate,
  setCandidates,

  /// A change to a cell's color mark (see [Puzzle.cellColors]). Touches
  /// neither the value nor the candidates.
  setColor,
}

/// A single reversible action on a cell.
class Move {
  final int row;
  final int col;
  final MoveType type;

  /// The value before the move (for undo).
  final int previousValue;

  /// The value after the move.
  final int newValue;

  /// Candidates before the move (for undo).
  final CandidateSet previousCandidates;

  /// Candidates after the move.
  final CandidateSet newCandidates;

  /// Candidates auto-removed from peer cells (for undo).
  /// Each entry is (row, col, value).
  final List<(int, int, int)> removedPeerCandidates;

  /// For [MoveType.setColor]: the color mark before and after the move,
  /// 0 for none.
  final int previousColor;
  final int newColor;

  Move({
    required this.row,
    required this.col,
    required this.type,
    this.previousValue = 0,
    this.newValue = 0,
    CandidateSet? previousCandidates,
    CandidateSet? newCandidates,
    this.removedPeerCandidates = const [],
    this.previousColor = 0,
    this.newColor = 0,
  }) : previousCandidates = previousCandidates ?? CandidateSet(),
       newCandidates = newCandidates ?? CandidateSet();

  @override
  String toString() =>
      'Move($type, R${row + 1}C${col + 1}, $previousValue→$newValue)';
}
