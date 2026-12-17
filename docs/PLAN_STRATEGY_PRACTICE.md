# Strategy Practice — Design

> Pick a strategy and play a full puzzle that needs it: the step from reading about a pattern to finding it on your own.

## Why

The strategy guide shows each strategy on a frozen board, and Spot the Pattern and Candidate Killer drill recognising it in isolation. A real puzzle is different: the pattern is buried among dozens of candidates, and nothing tells you it is there. Practice closes that gap. It is the most direct form of "teach, don't tell": the player knows which tool to bring, but has to find where it applies.

## What "needs" means

The solver always takes the easiest step available: it tries strategies in weight order. So if a strategy appears in a puzzle's solve path, the solve reached a point where nothing easier worked and that strategy did. The player has to find it, or something at least as hard, to get through.

The puzzle is also graded at the strategy's own level (the generator's tier targeting), so nothing from a harder level is needed. An X-Wing practice puzzle is a Medium puzzle with an X-Wing in it, not an Expert puzzle that happens to contain one.

We do not require the strategy to be the _hardest_ step. Many Medium puzzles that need an X-Wing also need a Swordfish. Requiring X-Wing to be the hardest step would make some strategies far rarer without making the practice better.

## Generating on the device

`PracticeGenerator.search` generates puzzles at the strategy's level until one uses it. It runs in short batches (about 0.8 s each) in a background isolate, so the game screen can show "Checked N puzzles" and stop as soon as the screen closes.

Measured on the development Mac, 600 puzzles per level, then up to 400 tries per strategy. A phone is roughly 3–5 times slower.

| Strategy                 | Level  | Share of puzzles at its level | Time per find (Mac) |
| ------------------------ | ------ | ----------------------------- | ------------------- |
| Hidden / Naked Single    | Beg.   | all / about 30%¹              | under 0.1 s         |
| Pointing, pairs          | Easy   | 8–89%                         | under 0.2 s         |
| Naked Triple, X-Wing     | Medium | 32–63%                        | about 0.2 s         |
| Hidden Triple, Swordfish | Medium | 5–10%                         | 1–1.2 s             |
| Wings, Unique Rectangles | Hard   | 5–65%                         | under 0.4 s         |
| Coloring and chains      | Expert | 27–56%                        | under 0.1 s         |
| ALS, Forcing Chain       | Master | 63–88%                        | about 0.1 s         |
| Sue de Coq               | Master | 2–5%                          | about 1.8 s         |
| Naked Quad               | Medium | under 0.5%                    | about 10 s          |
| Jellyfish                | Hard   | about 1 in 400                | about 7 s           |
| Hidden Quad              | Medium | none in 400                   | —                   |

¹ Normal Beginner puzzles keep at least 40 givens, and with that many a hidden single is always available first: a naked single was never needed in 600 of them. Practice digs Beginner puzzles down to 28 givens (`PracticeGenerator.beginnerMinGivens`, through `PuzzleGenerator`'s `minGivens` override), and about a third then need one.

## Bundled puzzles for the rare three

Naked Quad, Hidden Quad and Jellyfish are rare because their simpler equivalents almost always exist: the complement of a naked quad in a house is usually a hidden pair or triple, and a jellyfish's complement is a smaller fish. Searching for them on a phone would take minutes.

`tool/find_practice_puzzles.dart` searches for them on every core of a desktop and writes `lib/src/generator/practice_puzzles.dart`: 12 givens strings each, about 4 KB in total. Finding them took about 20 minutes on 11 cores, nearly all of it Hidden Quad (none turned up in 400 on-device-style tries). The app picks one at random, preferring puzzles the player has not played before (by its stats and saved games). A test solves every bundled puzzle and checks that it is still at its level, still unique, and still needs its strategy. If a solver change breaks that, run the tool again.

We considered leaving the three out ("too rare to practise") but chose completeness: a player reading the Jellyfish walkthrough should be able to try one.

## Where it lives

- **Train › Strategy Practice**: a list of every strategy by level. Tap one to play it, or open its walkthrough.
- **Practice** on each walkthrough's app bar (the walkthrough is reached from the Strategy Guide, the Difficulty Reference and the analysis screen's strategy summary).

The game screen title shows the strategy and "Practice · level". Solving offers another puzzle for the same strategy, and a saved practice game keeps its strategy (`Puzzle.practiceStrategy`, saved as `practiceStrategy`), so Continue and New Game stay in practice.

Practice games are real puzzles of their level, so they count in stats like any other game.
