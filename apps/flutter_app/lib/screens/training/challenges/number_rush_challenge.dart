import 'dart:math';

import '../../../services/training_storage_service.dart';

/// A single Number Rush challenge: a house with one missing digit.
class RushChallenge {
  final HouseType houseType;

  /// The house's nine cells; exactly one is null (the missing one).
  final List<int?> cells;

  final int answer;

  const RushChallenge({
    required this.houseType,
    required this.cells,
    required this.answer,
  });
}

/// Deals a Number Rush challenge from [houseTypes], never asking for
/// [lastAnswer] twice in a row.
RushChallenge nextRushChallenge(
  Random random, {
  required List<HouseType> houseTypes,
  required int lastAnswer,
}) {
  final type = houseTypes[random.nextInt(houseTypes.length)];
  final digits = List.generate(9, (i) => i + 1)..shuffle(random);
  var removeIndex = random.nextInt(9);
  if (digits[removeIndex] == lastAnswer) {
    removeIndex = (removeIndex + 1 + random.nextInt(8)) % 9;
  }
  final answer = digits[removeIndex];
  final cells = List<int?>.from(digits);
  cells[removeIndex] = null;
  return RushChallenge(houseType: type, cells: cells, answer: answer);
}
