# Sudoku

A comprehensive, fully offline Sudoku app that doesn't just let you play — it teaches you how to think. Built with every known solving strategy, a multi-layer hint system, and no tracking, no ads, no internet required.

## Features

- **Smart Puzzle Generation** — Puzzles are generated on the fly across 6 difficulty levels. A puzzle's level is the tier of the hardest strategy it needs (see [Difficulty Levels](#difficulty-levels)), and every puzzle can be solved by logic alone — no guessing.
- **Full Solving Engine** — Implements all 27 known Sudoku solving strategies, from naked singles to forcing chains, ALS, and Sue de Coq.
- **Multi-Layer Hints** — Hints guide your thinking, not hand you answers. From a gentle nudge ("look for 3 in box 4") to a strategy suggestion to the exact answer — each layer requires a deliberate long-press. Hints also point out wrong values and pencil marks that rule out the real answer.
- **Interactive Strategy Guide** — Step-through walkthroughs for all 27 strategies with narrated example boards showing highlights, eliminations, and placements. Plus a beginner-friendly "How to Solve Sudoku" guide.
- **Strategy Practice** — Pick any strategy and play a full puzzle that needs it: the step from reading a walkthrough to finding the pattern yourself. Start it from Train or from a strategy's walkthrough.
- **Training Games** — Six bite-sized drills to build Sudoku reflexes: Number Rush, Where Does N Go?, Candidate Fill, Bulls & Cows, Spot the Pattern and Candidate Killer. Three modes each (Chill, Quick, Sprint) with personal leaderboards.
- **Puzzle Analysis** — Full solve breakdown showing which strategies are needed at every step, with a solve-order heatmap and bottleneck identification.
- **Pencil Marks & Undo/Redo** — Full note-taking with auto-fill (long-press Notes) and move history support.
- **Color Marks** — Color mode paints cells in 8 colors, for working coloring chains and X-Chains by hand. Undoable and saved with the game.
- **Number-First & Erase-First Input** — Tap a digit then tap cells to fill, or toggle erase mode for quick corrections.
- **PDF Export** — Generate puzzles in bulk with optional rough work grids, solve-order hints at the back, and QR codes to open each puzzle in the app.
- **Import** — Type a puzzle from a book or newspaper into a blank grid, scan a printed QR code, or paste a puzzle string. Typed puzzles are checked for exactly one solution and rated (difficulty and hardest step) before you play. Scanning runs fully on-device (ZXing); on desktop, open a photo of the code instead.
- **Themes & Customization** — Dark, AMOLED, and light themes with 9 accent colors. Two board layouts: Circular (modern) and Classic (traditional). A highlight strength slider for dim screens. Smooth gameplay animations (togglable).
- **Player Stats** — Track solve times, streaks, completion rates, and detailed hint usage with per-difficulty leaderboards.
- **Save & Bookmark** — Save in-progress puzzles (Continue from the home screen), bookmark favorites, and export/import all your data — stats, saves, settings and training scores — as JSON. Import can merge with or replace what's on the device and backs up first; games are saved after every move, and saves are written crash-safely.
- **Accessibility & Layouts** — Screen reader labels on the board, number pad and controls; high-contrast colours when the system asks for them (Android: Settings › Display › Color contrast); text scaling. Side-by-side layout on tablets, foldables and desktop windows; phones stay portrait.
- **Keyboard Play** — Full keyboard control on desktop, in the game and the training games (see [Keyboard](#keyboard)).
- **CLI App** — A standalone command-line interface with TUI and classic modes.

## Platforms

| Platform | Technology            | Status | Minimum OS                     |
| -------- | --------------------- | ------ | ------------------------------ |
| Android  | Flutter               | Ready  | Android 7.0 (Flutter's minSdk) |
| iOS      | Flutter               | Ready  | iOS 16                         |
| macOS    | Flutter               | Ready  | macOS 14                       |
| Windows  | Flutter               | Ready  | —                              |
| Linux    | Flutter               | Ready  | —                              |
| CLI      | Dart (`dart compile`) | Ready  | —                              |
| Web      | TBD                   | —      | —                              |

iOS and macOS floors are a deliberate choice: we target recent OS versions
rather than carrying older ones (file_picker alone already needs iOS 14).
Raise them in the Xcode projects' `*_DEPLOYMENT_TARGET`. Plugins come in
through Swift Package Manager; there are no Podfiles.

Live camera scanning works on Android and iOS. Desktop builds open an image
of the QR code or take the pasted puzzle string instead.

## Project Structure

```
sudoku/
├── packages/
│   ├── sudoku_core/          # Pure Dart — all game logic
│   │   ├── lib/src/
│   │   │   ├── models/       # Board, Cell, Puzzle, Move, Difficulty
│   │   │   ├── generator/    # Puzzle generation targeting a difficulty tier
│   │   │   ├── solver/       # 27 solving strategies + backtracking
│   │   │   ├── hint/         # Multi-layer hint engine
│   │   │   ├── analysis/     # Post-game puzzle analysis
│   │   │   ├── guide/        # Strategy walkthroughs, difficulty reference
│   │   │   └── stats/        # Stats, saved puzzles, data export
│   │   └── test/
│   └── sudoku_pdf/           # Printable PDF layout shared by app and CLI
├── apps/
│   ├── flutter_app/          # Flutter UI (all platforms)
│   └── cli/                  # Terminal app (TUI + classic modes)
├── scripts/release.sh        # Version bump, release build, publish
├── docs/                     # Design notes for each feature
├── pubspec.yaml              # Pub workspace root (one pubspec.lock)
└── PROJECT_SCOPE.md
```

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.50+)
- [Dart SDK](https://dart.dev/get-dart) (3.14+, included with Flutter)
- For Android builds: a JDK that Gradle 9.5 supports (17 through 25; Android Studio's bundled JDK works)

The repo is a [pub workspace](https://dart.dev/tools/pub/workspaces): run
`flutter pub get` once at the root to resolve every package against the one
committed `pubspec.lock`.

### Flutter App

```bash
cd apps/flutter_app

# Run on your current platform
flutter run

# Or build a release
flutter build macos    # or apk, ios, windows, linux
```

#### Android release signing

The Play Store app uses **Play App Signing**: Google holds the app signing key,
and we sign each upload with a separate **upload key**. Because of that, losing
the upload key is recoverable — but only through a reset request that Google has
to approve, so keep it backed up off the machine (password manager / vault).

The upload key lives outside git, in two ignored files:

| File                                      | Contents                                                |
| ----------------------------------------- | ------------------------------------------------------- |
| `local/sudoku-release.jks`                | The upload keystore (PKCS12, alias `sudoku`)            |
| `apps/flutter_app/android/key.properties` | `storePassword`, `keyPassword`, `keyAlias`, `storeFile` |

`storeFile` is resolved relative to `apps/flutter_app/android/app/`, so it reads
`../../../../local/sudoku-release.jks`. Without `key.properties`, release builds
fail rather than quietly signing with the debug key (which Play rejects). To
try a release build locally without the key, opt in explicitly:
`ORG_GRADLE_PROJECT_allowDebugSigning=true flutter build apk --release`.

```bash
cd apps/flutter_app
flutter build appbundle --release   # build/app/outputs/bundle/release/app-release.aab
```

If the upload key is lost: generate a new keystore with `keytool -genkeypair`,
export its certificate with
`keytool -export -rfc -keystore local/sudoku-release.jks -alias sudoku -file upload_certificate.pem`,
and submit it in Play Console → Test and release → App integrity → App signing →
Upload key → **Request reset**. The new key works only once Google approves it.

### CLI

```bash
cd apps/cli

# Run directly
dart run bin/cli.dart

# With a specific difficulty
dart run bin/cli.dart -d hard

# Compile to standalone binary
dart compile exe bin/cli.dart -o sudoku
./sudoku
```

See [CLI README](apps/cli/README.md) for full command reference, key bindings, cross-compilation, and Homebrew setup.

### Running Tests

```bash
flutter pub get                               # once, at the repo root

(cd packages/sudoku_core && dart test)        # core logic
(cd packages/sudoku_core && dart test -P slow) # 600-puzzle strategy soundness run
(cd packages/sudoku_pdf && dart test)         # PDF layout
(cd apps/cli && dart test)                    # CLI
(cd apps/flutter_app && flutter test)         # Flutter app
```

CI runs formatting, analysis (with the stricter shared rules in
`analysis_options.strict.yaml`) and all of these on every push and pull
request.

### Releasing

`scripts/release.sh` cuts a release in three steps:

```bash
scripts/release.sh bump 1.7.0   # every version field; build number +1
# write the "## v1.7.0" section of CHANGELOG.md, commit
scripts/release.sh build        # checks + signed AAB, per-ABI APKs, macOS zip
# upload local/releases/v1.7.0/*.aab to Play Console
scripts/release.sh publish      # tag, push, GitHub release with the notes
```

`build` refuses to run without the upload key or a changelog entry, and
verifies the bundle carries the upload key's certificate. Publishing the
GitHub release triggers a workflow that attaches CLI binaries for Linux,
macOS and Windows. If one of them fails, rerun it for the tag with
`gh workflow run release-cli.yml -f tag=v1.7.0`; it replaces any binaries
already attached.

## Keyboard

| Key                    | Game                                            |
| ---------------------- | ----------------------------------------------- |
| Arrow keys             | Move the selection                              |
| 1–9 (or numpad)        | Enter a digit (or toggle a note in notes mode)  |
| Backspace / Delete     | Clear the cell                                  |
| N or P                 | Toggle notes mode                               |
| C                      | Toggle color mode (1–8 pick a color)            |
| Hold H                 | Hint — same hold-and-cooldown friction as touch |
| Ctrl/Cmd+Z, Ctrl/Cmd+Y | Undo, redo (Ctrl/Cmd+Shift+Z also redoes)       |
| Space                  | Pause; Space or Enter resumes                   |
| Esc                    | Deselect                                        |

Training games take digits, arrow keys, Enter, Backspace and Esc (which
asks before leaving a run).

## Difficulty Levels

Difficulty is determined by the most advanced solving strategy required — not by the number of givens. Strategies are weighted by how hard they are for humans (e.g., hidden singles are easier to spot than naked singles because you just scan a house for where a digit fits).

| Level    | Strategies Required                                        |
| -------- | ---------------------------------------------------------- |
| Beginner | Hidden Singles, Naked Singles                              |
| Easy     | + Pointing Pairs, Box/Line Reduction, Naked & Hidden Pairs |
| Medium   | + Naked & Hidden Triples/Quads, X-Wing, Swordfish          |
| Hard     | + Jellyfish, XY-Wing, XYZ-Wing, Unique Rectangles          |
| Expert   | + Simple Coloring, X-Chains, XY-Chains, AIC                |
| Master   | + Forcing Chains, ALS, Sue de Coq                          |

## Privacy

Zero data collection. No accounts, no telemetry, no third-party scripts, and the Android app does not even request internet access. Everything runs locally on your device; Android's own backup may copy your game data to your Google account if you have it turned on. See [PRIVACY_POLICY.md](PRIVACY_POLICY.md).

## License

[GPLv3](LICENSE)
