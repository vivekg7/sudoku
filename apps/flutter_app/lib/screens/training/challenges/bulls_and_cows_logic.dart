import 'dart:math';

/// A single Bulls & Cows guess and its result.
class BullsAndCowsGuess {
  /// The four digits guessed; empty for a guess lost to the timer.
  final List<int> digits;
  final int bulls;
  final int cows;
  final bool timedOut;

  const BullsAndCowsGuess({
    required this.digits,
    required this.bulls,
    required this.cows,
    this.timedOut = false,
  });

  /// A turn forfeited because the guess timer ran out.
  const BullsAndCowsGuess.timedOut()
    : digits = const [],
      bulls = 0,
      cows = 0,
      timedOut = true;
}

/// A four-digit secret (0-9), with repeated digits only if [allowRepeats].
List<int> generateSecret(Random random, {required bool allowRepeats}) {
  if (allowRepeats) return List.generate(4, (_) => random.nextInt(10));
  final digits = List.generate(10, (i) => i)..shuffle(random);
  return digits.sublist(0, 4);
}

/// Scores [guess] against [secret]: bulls are right digits in the right
/// place; cows are right digits in the wrong place, each secret digit
/// matched at most once.
({int bulls, int cows}) scoreGuess(List<int> secret, List<int> guess) {
  var bulls = 0;
  final secretCounts = List.filled(10, 0);
  final guessCounts = List.filled(10, 0);
  for (var i = 0; i < secret.length; i++) {
    if (guess[i] == secret[i]) {
      bulls++;
    } else {
      secretCounts[secret[i]]++;
      guessCounts[guess[i]]++;
    }
  }
  var cows = 0;
  for (var d = 0; d < 10; d++) {
    cows += min(secretCounts[d], guessCounts[d]);
  }
  return (bulls: bulls, cows: cows);
}
