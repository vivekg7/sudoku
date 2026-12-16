import '../models/difficulty.dart';

/// All solving strategy types, with the human-perceived [weight] and the
/// difficulty [tier] each one belongs to.
///
/// This enum is the single source of truth for strategy difficulty: the
/// solver orders its strategies by [weight], puzzles are graded by the
/// [tier] of the hardest strategy they need, and the in-app Difficulty
/// Reference lists each tier's strategies from here.
///
/// Declaration order is the teaching order used by the Difficulty Reference
/// and the strategy guides (tier by tier). It is not persisted - stats store
/// strategies by [name] - so it can change freely.
enum StrategyType {
  // Beginner: scanning for where a digit fits or what a cell must hold.
  // Hidden singles come first because humans find them easiest - you scan
  // a house for where a digit can go rather than eliminating all but one
  // candidate from a cell.
  hiddenSingle('Hidden Single', weight: 1, tier: Difficulty.beginner),
  nakedSingle('Naked Single', weight: 2, tier: Difficulty.beginner),

  // Easy: intersections and pairs.
  pointingPair('Pointing Pair', weight: 4, tier: Difficulty.easy),
  pointingTriple('Pointing Triple', weight: 4, tier: Difficulty.easy),
  boxLineReduction('Box/Line Reduction', weight: 5, tier: Difficulty.easy),
  nakedPair('Naked Pair', weight: 6, tier: Difficulty.easy),
  hiddenPair('Hidden Pair', weight: 6, tier: Difficulty.easy),

  // Medium: larger subsets and basic fish.
  nakedTriple('Naked Triple', weight: 10, tier: Difficulty.medium),
  hiddenTriple('Hidden Triple', weight: 10, tier: Difficulty.medium),
  nakedQuad('Naked Quad', weight: 14, tier: Difficulty.medium),
  hiddenQuad('Hidden Quad', weight: 14, tier: Difficulty.medium),
  xWing('X-Wing', weight: 16, tier: Difficulty.medium),
  swordfish('Swordfish', weight: 20, tier: Difficulty.medium),

  // Hard: jellyfish, wings and unique rectangles.
  jellyfish('Jellyfish', weight: 25, tier: Difficulty.hard),
  xyWing('XY-Wing', weight: 28, tier: Difficulty.hard),
  xyzWing('XYZ-Wing', weight: 30, tier: Difficulty.hard),
  uniqueRectangleType1(
    'Unique Rectangle Type 1',
    weight: 26,
    tier: Difficulty.hard,
  ),
  uniqueRectangleType2(
    'Unique Rectangle Type 2',
    weight: 28,
    tier: Difficulty.hard,
  ),
  uniqueRectangleType3(
    'Unique Rectangle Type 3',
    weight: 30,
    tier: Difficulty.hard,
  ),
  uniqueRectangleType4(
    'Unique Rectangle Type 4',
    weight: 30,
    tier: Difficulty.hard,
  ),

  // Expert: coloring and chains.
  simpleColoring('Simple Coloring', weight: 35, tier: Difficulty.expert),
  xChain('X-Chain', weight: 40, tier: Difficulty.expert),
  xyChain('XY-Chain', weight: 45, tier: Difficulty.expert),
  alternatingInferenceChain(
    'Alternating Inference Chain',
    weight: 50,
    tier: Difficulty.expert,
  ),

  // Master: forcing chains, ALS, Sue de Coq.
  forcingChain('Forcing Chain', weight: 60, tier: Difficulty.master),
  almostLockedSet('Almost Locked Set', weight: 55, tier: Difficulty.master),
  sueDeCoq('Sue de Coq', weight: 55, tier: Difficulty.master),

  // Not logical techniques.
  /// Trial and error - only a fallback when no logical strategy applies.
  /// Weighted above every logical strategy so it always counts as hardest.
  backtracking('Backtracking', weight: 70, tier: Difficulty.master),

  /// A hint that a placed value is wrong. Never part of a solve path.
  wrongValue('Wrong Value', weight: 0, tier: Difficulty.beginner),

  /// A hint that a cell's notes rule out its correct digit. Never part of a
  /// solve path.
  wrongNote('Wrong Note', weight: 0, tier: Difficulty.beginner);

  /// Human-readable name.
  final String label;

  /// Human-perceived difficulty. Higher = harder for a human. Calibrated to
  /// human experience, not computational cost: hidden singles are the
  /// easiest (scan one house), naked singles need a cell's candidates.
  ///
  /// Weights never decrease from one tier to the next, so sorting by weight
  /// also sorts by tier.
  final int weight;

  /// The difficulty level this strategy belongs to. A puzzle's level is the
  /// tier of the hardest strategy it needs.
  final Difficulty tier;

  const StrategyType(this.label, {required this.weight, required this.tier});

  /// Whether this is a logical solving technique (shown in the Difficulty
  /// Reference and strategy guides), as opposed to backtracking or a
  /// mistake-correction hint.
  bool get isLogical =>
      this != backtracking && this != wrongValue && this != wrongNote;

  /// The logical strategies of [tier], in teaching order.
  static List<StrategyType> ofTier(Difficulty tier) => [
    for (final s in values)
      if (s.isLogical && s.tier == tier) s,
  ];

  /// The hardest of [types] by [weight], or `null` if [types] is empty.
  /// Ties keep the first one seen.
  static StrategyType? hardestOf(Iterable<StrategyType> types) {
    StrategyType? hardest;
    for (final t in types) {
      if (hardest == null || t.weight > hardest.weight) hardest = t;
    }
    return hardest;
  }
}
