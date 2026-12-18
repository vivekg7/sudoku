# Changelog

All notable changes to this project will be documented in this file.

## v1.8.1 — 2026-12-18

- The app is available again on Google Play for devices without a rear camera, such as tablets with only a front camera, Chromebooks and cars. v1.8.0 never reached Play because of this

---

## v1.8.0 — 2026-12-18

New ways to learn and play: practise a chosen strategy, mark cells with colors, and type in puzzles from books.

- **Strategy practice**: pick any strategy, from Train or from its walkthrough, and play a full puzzle that needs it
- **Color marks**: a Color button turns the number pad into 8 colors for marking cells while you work a chain. Undo works on them and they are saved with the game
- **Type in a puzzle**: Scan is now Import, with a blank grid for puzzles from books and newspapers. The app checks the puzzle has exactly one solution and tells you how hard it is before you play
- **Highlight strength**: a slider in Settings › Appearance makes the row, column and same-digit highlights stronger for dim screens

---

## v1.7.1 — 2026-12-18

Fixes found testing v1.7.0 on a phone and a tablet.

- Your game is saved a second after every move, so nothing is lost if Android restarts the app (for example after a contrast or wallpaper change) or it is closed unexpectedly
- The Scan screen's "Open image…" button is no longer hidden behind the navigation bar, and long screens (settings, stats, analysis, guides) scroll clear of it
- With Android's high colour contrast on, the difficulty buttons on the home screen are readable again
- The analysis score breakdown shows the level cap, so its rows add up to the total
- Screen readers now name the theme, hint, accent colour and PDF count buttons, and the board is announced as one item instead of covering the whole screen
- Tablets get a bigger board and number pad
- The solved dialog's buttons are laid out more clearly

---

## v1.7.0 — 2026-12-16

**Privacy and your data**

- Truly offline: QR codes are now read on-device by the open-source ZXing library. Google ML Kit, Firebase usage logging and the internet permission are gone, and the Android app is about 9 MB smaller
- Saves are crash-safe: a damaged file is set aside instead of wiping your stats, and one unreadable record no longer loses the rest
- Import shows what the file holds and asks whether to merge or replace, backs up your current data first, and can be undone
- Export now also includes settings and training scores
- Android backup is limited to game data, and the privacy policy now explains it

**Puzzles and solving**

- Difficulty levels now match the in-app Difficulty Reference: a puzzle's level is the hardest strategy it needs. Every level is harder than before, and Master now really needs Master techniques
- Puzzle generation no longer fails on Hard and Master
- X-Chain no longer suggests wrong eliminations in hints and analysis
- XY-Wing, Unique Rectangles (now in both orientations), Simple Coloring (colour wrap) and Sue de Coq (now the real technique) find every pattern they should
- Forcing Chain is now the last resort, after ALS and Sue de Coq
- Hints point out pencil marks that rule out a cell's real answer
- Analysis bottlenecks now show the advanced step that unlocked a placement
- Fixed four strategy walkthroughs that taught the wrong thing

**Playing**

- Continue your last game from the home screen, and open the analysis straight from the solved dialog
- Analyze now works for resumed and scanned puzzles
- Bookmarks are kept when you play or solve a bookmarked puzzle
- The clock pauses while the app is in the background or a confirmation is open, hint cooldowns count game time, and solve times are exact
- Stats now record solved, analyzed and abandoned games, so completion rate and streaks are meaningful
- Smoother play: the board no longer redraws every second, and hints and analysis run in the background

**Layouts and accessibility**

- Side-by-side layout on tablets, foldables and desktop windows; phones stay in portrait
- Screen reader support, high-contrast colours and large-text layouts
- Full keyboard play on desktop (see the README)
- On desktop, scan by opening an image of the QR code or pasting the puzzle code; windows are titled and sized for the board

**Training**

- Challenges are prepared in the background, so rounds no longer stall
- Leaving a run asks first, and rounds pause while the app is in the background
- Keyboard and screen reader support in every game
- Fixed Candidate Killer's Chill mode freezing the app, and Bulls & Cows losing the score if you left during the final pause

**Command-line app**

- The terminal is always restored, even after Ctrl-C, `kill` or a crash; the game uses the alternate screen and follows window resizes
- Saves and stats live in your user data folder (old files are moved there), and overwriting a save asks first
- Hints have the same cooldowns as the app; `--import` checks the puzzle has exactly one solution; new `--version`
- PDF export uses every CPU core and shares the app's layout

---

## v1.6.1 — 2026-12-16

- Updated to the latest Flutter and all packages
- Importing data now works with files that have no direct path on Android (e.g. picked from a cloud drive)
- macOS app now requires macOS 14 or newer

---

## v1.6.0 — 2026-04-04

- 4 new training games: Candidate Fill, Bulls & Cows, Spot the Pattern, Candidate Killer
- Share puzzle feature with QR code
- 79 new inspirational quotes from diverse origins
- Persist hint counts and mistake count across saved games
- Fix hint system: wrong house for nudges, repeating hints for candidate removals
- Improved saved games tile layout for small screens

---

## v1.5.0 — 2026-03-27

- "Where Does N Go?" training game — find the only cell for a digit on a full board
- Erase-first mode for quick erasing without cell selection
- Swipe navigation in strategy walkthroughs
- Numpad redesigned as two rows with larger buttons
- Portrait-only lock on all devices
- Fix hints ignoring wrong values, stale candidates, input mode deactivation, and Rush leaderboard bugs

---

## v1.4.0 — 2026-03-22

- Training Hub with Number Rush — a timed game to practice speed-placing digits, with difficulty levels and a leaderboard
- Number-first mode now respects pencil/notes mode — tapping cells toggles candidates
- Cells with matching candidates are highlighted when a number is selected
- Erase button exits number-first mode when no cell is selected

---

## v1.3.1 — 2026-03-21

- Auto-save game progress on app suspend/close via lifecycle observer
- Persist pencil mark candidates across save/resume

---

## v1.3.0 — 2026-03-21

- Interactive Strategy Guide with step-through walkthroughs for all 27 strategies
- How to Solve Sudoku beginner guide
- Difficulty & Strategy Reference screen
- Puzzle Analysis with full solve breakdown and candidate notes
- Auto-fill all notes via long-press on Notes button
- Unified confirmation dialogs as bottom sheets with candidate note highlighting
- CLI homepage, PDF export, and timer restore on saved games

---

## v1.2.0 — 2026-03-18

- Circular board layout (new default) with layout picker
- AMOLED theme and 3 new accent colors
- Gameplay animations with settings toggle
- Graduated hint friction (long-press, cooldowns, confirmation)
- Mistake and hint counters on game screen
- Independent assist toggles replacing tiered levels
- Redesigned stats with per-difficulty tabs and leaderboards

---

## v1.1.0 — 2026-03-15

- Dark mode — light, dark, or follow system
- 6 accent color themes
- 90 inspirational quotes from Indian wisdom traditions
- New Settings page with configurable hints, timer, pencil notes, and highlighting
- Long-press to erase a cell
- Full theme-aware UI across all screens
- About dialog with app info and GitHub link

---

## v1.0.0 — 2026-03-15

First release! A fully offline Sudoku app that teaches you how to think.

- 6 difficulty levels tuned by solving strategies, not just given count
- 27 solving strategies — from Naked Singles to Forcing Chains
- Multi-layer hints: nudge → strategy → answer
- Pencil marks, undo/redo, number-first input
- Timer, stats, streaks, and hint usage tracking
- Save, resume, and bookmark puzzles
- PDF export in bulk with rough-work grids and QR code
- Export/import all data as JSON
