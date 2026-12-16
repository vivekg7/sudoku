import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

import '../../../services/training_storage_service.dart';
import 'challenge_support.dart';

/// A Candidate Killer round: a board on which [step] eliminates candidates;
/// the player has to find them all.
class KillerChallenge {
  final List<List<int>> boardValues;
  final List<List<bool>> isGiven;

  /// The solver's candidates, row-major (81 sets).
  final List<Set<int>> candidates;

  /// The strategy step — the answer key.
  final SolveStep step;

  /// Chill mode: the pattern's own cells.
  final Set<(int, int)> highlightCells;

  /// Quick mode: the houses the eliminations fall in.
  final Set<(int, int)> regionHintCells;

  const KillerChallenge({
    required this.boardValues,
    required this.isGiven,
    required this.candidates,
    required this.step,
    this.highlightCells = const {},
    this.regionHintCells = const {},
  });

  /// The correct eliminations as (row, col, digit).
  Set<(int, int, int)> get eliminations =>
      step.eliminations.map((e) => (e.row, e.col, e.value)).toSet();
}

// No singles: they place digits rather than eliminate candidates.
const _chillStrategies = {
  StrategyType.pointingPair,
  StrategyType.pointingTriple,
  StrategyType.boxLineReduction,
  StrategyType.nakedPair,
  StrategyType.hiddenPair,
};

const _quickStrategies = {
  ..._chillStrategies,
  StrategyType.nakedTriple,
  StrategyType.hiddenTriple,
  StrategyType.nakedQuad,
  StrategyType.hiddenQuad,
  StrategyType.xWing,
  StrategyType.swordfish,
};

const _sprintStrategies = {
  ..._quickStrategies,
  StrategyType.jellyfish,
  StrategyType.xyWing,
  StrategyType.xyzWing,
  StrategyType.uniqueRectangleType1,
  StrategyType.uniqueRectangleType2,
  StrategyType.uniqueRectangleType3,
  StrategyType.uniqueRectangleType4,
  StrategyType.simpleColoring,
  StrategyType.xChain,
  StrategyType.xyChain,
  StrategyType.alternatingInferenceChain,
  StrategyType.forcingChain,
  StrategyType.almostLockedSet,
  StrategyType.sueDeCoq,
};

/// The strategies a mode can ask about.
Set<StrategyType> killerPool(CandidateKillerMode mode) => switch (mode) {
  CandidateKillerMode.chill => _chillStrategies,
  CandidateKillerMode.quick => _quickStrategies,
  CandidateKillerMode.sprint => _sprintStrategies,
};

List<Difficulty> _difficultiesFor(CandidateKillerMode mode) => switch (mode) {
  // Chill asks for intersections and pairs. Easy puzzles have been graded
  // so that they rarely need either — with Easy alone, Chill could search
  // forever — so Medium puzzles, whose solve paths reliably pass through
  // them, are in the mix too. The pool still limits what gets asked.
  CandidateKillerMode.chill => [Difficulty.easy, Difficulty.medium],
  CandidateKillerMode.quick => [Difficulty.medium],
  CandidateKillerMode.sprint => [
    Difficulty.hard,
    Difficulty.expert,
    Difficulty.master,
  ],
};

/// What to generate: the mode, the run's strategy history (for variety) and
/// an optional seed for repeatable tests.
typedef KillerRequest = ({
  CandidateKillerMode mode,
  List<StrategyType> recent,
  Map<StrategyType, int> counts,
  int? seed,
});

/// Generates a Candidate Killer round, or null if none turned up.
KillerChallenge? generateKillerChallenge(KillerRequest request) {
  final mode = request.mode;
  final pool = killerPool(mode);
  bool accepts(SolveStep step) =>
      pool.contains(step.strategy) && step.eliminations.isNotEmpty;

  final found = findPracticeStep(
    random: Random(request.seed),
    difficulties: _difficultiesFor(mode),
    accepts: accepts,
    acceptsRelaxed: accepts,
    recent: request.recent,
    counts: request.counts,
  );
  if (found == null) return null;
  final (:board, :step) = found;

  return KillerChallenge(
    boardValues: snapshotValues(board),
    isGiven: snapshotGivens(board),
    candidates: snapshotCandidates(board),
    step: step,
    highlightCells: mode == CandidateKillerMode.chill
        ? step.involvedCells.map((c) => (c.row, c.col)).toSet()
        : const {},
    regionHintCells: mode == CandidateKillerMode.quick
        ? regionHintCells(step.eliminations)
        : const {},
  );
}

/// Quick mode's hint: every row, column and box holding eliminations, for
/// each kind that covers them in two houses or fewer; failing that, the
/// elimination cells themselves.
Set<(int, int)> regionHintCells(List<Elimination> eliminations) {
  final rows = {for (final e in eliminations) e.row};
  final cols = {for (final e in eliminations) e.col};
  final boxes = {for (final e in eliminations) (e.row ~/ 3) * 3 + e.col ~/ 3};

  final cells = <(int, int)>{
    if (rows.length <= 2)
      for (final r in rows) ...houseCells(HouseType.row, r),
    if (cols.length <= 2)
      for (final c in cols) ...houseCells(HouseType.column, c),
    if (boxes.length <= 2)
      for (final b in boxes) ...houseCells(HouseType.box, b),
  };
  if (cells.isEmpty) {
    for (final e in eliminations) {
      cells.add((e.row, e.col));
    }
  }
  return cells;
}
