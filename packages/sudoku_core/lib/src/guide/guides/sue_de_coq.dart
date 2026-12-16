import '../../models/difficulty.dart';
import '../../solver/strategy_type.dart';
import '../strategy_guide.dart';

List<Set<int>> _candidates(Map<int, Set<int>> sparse) {
  return List.generate(81, (i) => sparse[i] ?? const {});
}

// ---------------------------------------------------------------------------
// Sue de Coq
// ---------------------------------------------------------------------------
//
// Box-line intersection: box 0, row 0. (0,2)=7 is filled, so the
// intersection has 2 empty cells, (0,0) {1,2,5} and (0,1) {1,2,8}:
// 2 cells, 4 digits {1,2,5,8} (N+2).
//
// Row cell (0,6) {1,5} and box cell (2,1) {2,8} share no digit. The four
// cells hold only {1,2,5,8}, all different, so each digit is used once:
//   1, 5 can't go in the box cell -> they sit in row 0 (intersection or
//         (0,6)): eliminate 1 and 5 from the rest of row 0.
//   2, 8 can't go in the row cell -> they sit in box 0: eliminate 2 and 8
//         from the rest of box 0.

final sueDeCoqGuide = StrategyGuide(
  strategy: StrategyType.sueDeCoq,
  difficulty: Difficulty.master,
  intro:
      'Where a box meets a line, two cells hold four digits. One cell '
      'in the line and one in the box soak up the extras - locking '
      'digits to the line or to the box.',
  board: [
    [0, 0, 7, 0, 0, 0, 0, 0, 0], // (0,2)=7 -> intersection is 2 cells
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
  ],
  candidates: _candidates({
    // Intersection cells: box 0 ∩ row 0 (cols 0-1, since (0,2)=7)
    0 * 9 + 0: {1, 2, 5},
    0 * 9 + 1: {1, 2, 8},
    // Rest of row 0
    0 * 9 + 4: {3, 5, 9}, // loses 5
    0 * 9 + 6: {1, 5}, // the row cell
    0 * 9 + 8: {1, 4, 6}, // loses 1
    // Rest of box 0
    1 * 9 + 0: {2, 3, 9}, // loses 2
    1 * 9 + 2: {4, 6, 8}, // loses 8
    2 * 9 + 1: {2, 8}, // the box cell
  }),
  steps: [
    GuideStep(
      caption:
          'Look at where box 1 meets row 1 - two empty cells. '
          'Together they hold four digits: {1, 2, 5, 8}. '
          'Two cells, four digits - two more than they can use.',
      highlightCells: {(0, 0), (0, 1)},
      highlightCandidates: {
        (0, 0, 1),
        (0, 0, 2),
        (0, 0, 5),
        (0, 1, 1),
        (0, 1, 2),
        (0, 1, 8),
      },
    ),
    GuideStep(
      caption:
          'Elsewhere in row 1, this cell can only be 1 or 5 - '
          'two of the intersection\'s digits.',
      highlightCells: {(0, 0), (0, 1), (0, 6)},
      highlightCandidates: {(0, 6, 1), (0, 6, 5)},
    ),
    GuideStep(
      caption:
          'Elsewhere in box 1, this cell can only be 2 or 8 - '
          'the other two. The row cell and the box cell share no digit.',
      highlightCells: {(0, 0), (0, 1), (2, 1)},
      highlightCandidates: {(2, 1, 2), (2, 1, 8)},
    ),
    GuideStep(
      caption:
          'These four cells can only hold 1, 2, 5 and 8, and no two '
          'of them can repeat a digit: the intersection and row cell '
          'share a row, the intersection and box cell share a box, and '
          'the row and box cells have no digit in common. Four cells, '
          'four digits - each digit is used exactly once here.',
      highlightCells: {(0, 0), (0, 1), (0, 6), (2, 1)},
    ),
    GuideStep(
      caption:
          '1 and 5 can\'t go in the box cell, so they land in the '
          'intersection or the row cell - in row 1 either way. '
          'Eliminate 1 and 5 from the rest of row 1.',
      highlightCells: {(0, 0), (0, 1), (0, 6)},
      eliminateCandidates: {(0, 4, 5), (0, 8, 1)},
    ),
    GuideStep(
      caption:
          '2 and 8 can\'t go in the row cell, so they stay inside '
          'box 1. Eliminate 2 and 8 from the rest of box 1.',
      highlightCells: {(0, 0), (0, 1), (2, 1)},
      eliminateCandidates: {(1, 0, 2), (1, 2, 8)},
    ),
    GuideStep(
      caption:
          'Sue de Coq: a box-line intersection with two extra digits, '
          'plus cells in the line and in the box that absorb them '
          'without sharing a digit. Each digit is then locked to the '
          'line or the box. One of the rarest strategies.',
    ),
  ],
);
