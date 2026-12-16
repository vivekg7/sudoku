import 'dart:math';

import 'package:sudoku_core/sudoku_core.dart';

import '../../../services/training_storage_service.dart';
import 'challenge_support.dart';

/// A Spot the Pattern round: a board where [correctStrategy] applies next,
/// and four strategy names to choose from.
class PatternChallenge {
  final List<List<int>> boardValues;
  final List<Set<int>> candidates;
  final List<List<bool>> isGiven;
  final StrategyType correctStrategy;

  /// [correctStrategy] and three distractors, shuffled.
  final List<StrategyType> options;

  /// The solver step, for showing the pattern afterwards.
  final SolveStep step;

  const PatternChallenge({
    required this.boardValues,
    required this.candidates,
    required this.isGiven,
    required this.correctStrategy,
    required this.options,
    required this.step,
  });
}

// ---------------------------------------------------------------------------
// Strategy pools & sub-families
// ---------------------------------------------------------------------------

const _chillStrategies = {
  StrategyType.hiddenSingle,
  StrategyType.nakedSingle,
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
  StrategyType.jellyfish,
};

const _sprintStrategies = {
  ..._quickStrategies,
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

/// Singles are trivially easy to spot — skipped in Quick and Sprint.
const _singles = {StrategyType.hiddenSingle, StrategyType.nakedSingle};

const _subFamilies = <String, Set<StrategyType>>{
  'singles': {StrategyType.nakedSingle, StrategyType.hiddenSingle},
  'tuples': {
    StrategyType.nakedPair,
    StrategyType.hiddenPair,
    StrategyType.nakedTriple,
    StrategyType.hiddenTriple,
    StrategyType.nakedQuad,
    StrategyType.hiddenQuad,
  },
  'intersections': {
    StrategyType.pointingPair,
    StrategyType.pointingTriple,
    StrategyType.boxLineReduction,
  },
  'fish': {StrategyType.xWing, StrategyType.swordfish, StrategyType.jellyfish},
  'wings': {StrategyType.xyWing, StrategyType.xyzWing},
  'urs': {
    StrategyType.uniqueRectangleType1,
    StrategyType.uniqueRectangleType2,
    StrategyType.uniqueRectangleType3,
    StrategyType.uniqueRectangleType4,
  },
  'chains': {
    StrategyType.simpleColoring,
    StrategyType.xChain,
    StrategyType.xyChain,
    StrategyType.alternatingInferenceChain,
    StrategyType.forcingChain,
  },
  'advancedSets': {StrategyType.almostLockedSet, StrategyType.sueDeCoq},
};

/// The strategies a mode can ask about.
Set<StrategyType> patternPool(SpotThePatternMode mode) => switch (mode) {
  SpotThePatternMode.chill => _chillStrategies,
  SpotThePatternMode.quick => _quickStrategies,
  SpotThePatternMode.sprint => _sprintStrategies,
};

List<Difficulty> _difficultiesFor(SpotThePatternMode mode) => switch (mode) {
  SpotThePatternMode.chill => [Difficulty.beginner, Difficulty.easy],
  SpotThePatternMode.quick => [Difficulty.medium],
  SpotThePatternMode.sprint => [
    Difficulty.hard,
    Difficulty.expert,
    Difficulty.master,
  ],
};

String? _subFamilyOf(StrategyType s) {
  for (final entry in _subFamilies.entries) {
    if (entry.value.contains(s)) return entry.key;
  }
  return null;
}

/// Strategies other than [s] in [s]'s difficulty tier, within [pool].
Set<StrategyType> _sameTier(StrategyType s, Set<StrategyType> pool) {
  final tier = Solver.classifyDifficulty(s);
  return pool
      .where((t) => t != s && Solver.classifyDifficulty(t) == tier)
      .toSet();
}

/// Strategies other than [s] in [s]'s sub-family, within [pool].
Set<StrategyType> _sameSubFamily(StrategyType s, Set<StrategyType> pool) {
  final family = _subFamilyOf(s);
  if (family == null) return {};
  return pool.where((t) => t != s && _subFamilies[family]!.contains(t)).toSet();
}

enum _Tightness { wide, sameTier, sameSubFamily }

/// Distractors get closer to the answer as a run goes on.
_Tightness _tightnessForRound(SpotThePatternMode mode, int round) =>
    switch (mode) {
      SpotThePatternMode.chill =>
        round < 5 ? _Tightness.wide : _Tightness.sameTier,
      SpotThePatternMode.quick =>
        round < 3
            ? _Tightness.wide
            : round < 10
            ? _Tightness.sameTier
            : _Tightness.sameSubFamily,
      SpotThePatternMode.sprint =>
        round < 2
            ? _Tightness.wide
            : round < 7
            ? _Tightness.sameTier
            : _Tightness.sameSubFamily,
    };

/// Three wrong answers for a round whose answer is [correct].
///
/// Early rounds draw from the whole pool; later ones from the same
/// difficulty tier, then the same sub-family. Sub-family siblings are
/// avoided until then, since they might also apply to the board.
List<StrategyType> pickDistractors(
  StrategyType correct, {
  required SpotThePatternMode mode,
  required int round,
  required Random random,
}) {
  final pool = patternPool(mode);
  final sameFamily = _sameSubFamily(correct, pool);

  var candidates = switch (_tightnessForRound(mode, round)) {
    _Tightness.sameSubFamily when sameFamily.length >= 3 => sameFamily,
    // Sub-family too small: fall back to the same tier, plus the family.
    _Tightness.sameSubFamily => _sameTier(
      correct,
      pool,
    ).difference(sameFamily)..addAll(sameFamily),
    _Tightness.sameTier => _sameTier(correct, pool).difference(sameFamily),
    _Tightness.wide =>
      pool.where((s) => s != correct).toSet().difference(sameFamily),
  };

  // If still not enough, widen; as a last resort include the sub-family.
  if (candidates.length < 3) {
    candidates = {
      ...candidates,
      ...pool.where((s) => s != correct && !sameFamily.contains(s)),
    };
  }
  if (candidates.length < 3) {
    candidates = {...candidates, ...pool.where((s) => s != correct)};
  }

  final list = candidates.toList()..shuffle(random);
  return list.take(3).toList();
}

/// What to generate: the mode, the round number (for distractor
/// tightness), the run's strategy history (for variety) and an optional
/// seed for repeatable tests.
typedef PatternRequest = ({
  SpotThePatternMode mode,
  int round,
  List<StrategyType> recent,
  Map<StrategyType, int> counts,
  int? seed,
});

/// Generates a Spot the Pattern round, or null if none turned up.
PatternChallenge? generatePatternChallenge(PatternRequest request) {
  final mode = request.mode;
  final random = Random(request.seed);
  final pool = patternPool(mode);
  final skipSingles = mode != SpotThePatternMode.chill;

  final found = findPracticeStep(
    random: random,
    difficulties: _difficultiesFor(mode),
    accepts: (step) =>
        pool.contains(step.strategy) &&
        !(skipSingles && _singles.contains(step.strategy)),
    acceptsRelaxed: (step) => pool.contains(step.strategy),
    recent: request.recent,
    counts: request.counts,
  );
  if (found == null) return null;
  final (:board, :step) = found;

  final distractors = pickDistractors(
    step.strategy,
    mode: mode,
    round: request.round,
    random: random,
  );
  return PatternChallenge(
    boardValues: snapshotValues(board),
    candidates: snapshotCandidates(board),
    isGiven: snapshotGivens(board),
    correctStrategy: step.strategy,
    options: [step.strategy, ...distractors]..shuffle(random),
    step: step,
  );
}
