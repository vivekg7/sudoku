import '../../models/difficulty.dart';
import '../../solver/strategy_type.dart';
import '../strategy_guide.dart';

List<Set<int>> _candidates(Map<int, Set<int>> sparse) {
  return List.generate(81, (i) => sparse[i] ?? const {});
}

// ---------------------------------------------------------------------------
// X-Chain
// ---------------------------------------------------------------------------
//
// A chain for candidate 2 whose links alternate strong / weak / strong:
//   Row 0: (0,1) == (0,7)   strong (only two 2s in row 0)
//   Col 7: (0,7) -- (5,7)   used as the weak link (they share column 7)
//   Row 5: (5,7) == (5,2)   strong (only two 2s in row 5)
//
// Three links, starting and ending strong: if (0,1) is not 2 then (0,7)
// is, so (5,7) is not, so (5,2) is. One endpoint must be 2.
// Target (3,1) sees (0,1) via col 1 and (5,2) via box 3.

final xChainGuide = StrategyGuide(
  strategy: StrategyType.xChain,
  difficulty: Difficulty.expert,
  intro:
      'A chain for one digit whose links alternate strong and weak - '
      'one end must hold the digit, so cells seeing both ends can\'t.',
  board: [
    [0, 0, 0, 0, 0, 0, 0, 0, 0],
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
    // Chain nodes for candidate 2:
    0 * 9 + 1: {2, 5, 8}, // endpoint A
    0 * 9 + 7: {2, 4, 9}, // link
    5 * 9 + 7: {2, 3, 6}, // link
    5 * 9 + 2: {1, 2, 7}, // endpoint B
    // Extra 2s to prevent col 1 and box 3 from being conjugate pairs
    6 * 9 + 1: {2, 3, 8}, // 2 in col 1
    4 * 9 + 0: {2, 6, 9}, // 2 in box 3
    // Target: sees (0,1) via col 1 and (5,2) via box 3
    3 * 9 + 1: {2, 6, 9}, // will be eliminated
  }),
  steps: [
    GuideStep(
      caption:
          'Focus on candidate 2. In row 1, it appears in '
          'only two cells - a strong link. '
          'If one isn\'t 2, the other must be.',
      highlightCells: {(0, 1), (0, 7)},
      highlightCandidates: {(0, 1, 2), (0, 7, 2)},
    ),
    GuideStep(
      caption:
          'Now step down column 8 - a weak link. Two cells in one '
          'column can\'t both be 2, so if the second cell is 2, '
          'this one isn\'t.',
      highlightCells: {(0, 1), (0, 7), (5, 7)},
      highlightCandidates: {(0, 1, 2), (0, 7, 2), (5, 7, 2)},
    ),
    GuideStep(
      caption:
          'Finish with another strong link along row 6: if the third '
          'cell isn\'t 2, the last one is. Strong, weak, strong - '
          'the chain starts and ends with a strong link.',
      highlightCells: {(0, 1), (0, 7), (5, 7), (5, 2)},
      highlightCandidates: {(0, 1, 2), (0, 7, 2), (5, 7, 2), (5, 2, 2)},
    ),
    GuideStep(
      caption:
          'Read it from the start: if the first cell isn\'t 2, '
          'the last cell is. So one of the two ends must be 2. '
          'Any cell seeing both ends can\'t have 2.',
      highlightCells: {(0, 1), (5, 2), (3, 1)},
      highlightCandidates: {(0, 1, 2), (5, 2, 2), (3, 1, 2)},
    ),
    GuideStep(
      caption:
          'This cell shares a column with one endpoint '
          'and a box with the other. Eliminate 2.',
      highlightCells: {(0, 1), (5, 2)},
      highlightCandidates: {(0, 1, 2), (5, 2, 2)},
      eliminateCandidates: {(3, 1, 2)},
    ),
    GuideStep(
      caption:
          'X-Chain: for one digit, link cells strong, weak, strong... '
          'starting and ending with a strong link (a house with only '
          'two spots). One end must hold the digit - eliminate it '
          'from cells seeing both ends.',
    ),
  ],
);
