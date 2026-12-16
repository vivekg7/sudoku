# Sudoku

A comprehensive, fully offline Sudoku app that doesn't just let you play — it teaches you how to think. Built with every known solving strategy, a multi-layer hint system, and no tracking, no ads, no internet required.

## Features

- **Smart Puzzle Generation** — Puzzles are generated on the fly across 6 difficulty levels, tuned by the solving strategies required — not just the number of givens.
- **Full Solving Engine** — Implements all 27 known Sudoku solving strategies, from naked singles to forcing chains, ALS, and Sue de Coq.
- **Multi-Layer Hints** — Hints guide your thinking, not hand you answers. From a gentle nudge ("look for 3 in box 4") to a strategy suggestion to the exact answer — each layer requires a deliberate long-press.
- **Interactive Strategy Guide** — Step-through walkthroughs for all 27 strategies with narrated example boards showing highlights, eliminations, and placements. Plus a beginner-friendly "How to Solve Sudoku" guide.
- **Training Games** — Bite-sized drills to build Sudoku reflexes. Number Rush (find the missing digit against the clock) and Where Does N Go? (spot the only cell for a digit on a full board). Three modes each with personal leaderboards.
- **Puzzle Analysis** — Full solve breakdown showing which strategies are needed at every step, with a solve-order heatmap and bottleneck identification.
- **Pencil Marks & Undo/Redo** — Full note-taking with auto-fill (long-press Notes) and move history support.
- **Number-First & Erase-First Input** — Tap a digit then tap cells to fill, or toggle erase mode for quick corrections.
- **PDF Export** — Generate puzzles in bulk with optional rough work grids, solve-order hints at the back, and QR codes to open each puzzle in the app.
- **QR Scanner** — Scan printed puzzle QR codes to play them interactively.
- **Themes & Customization** — Dark, AMOLED, and light themes with 9 accent colors. Two board layouts: Circular (modern) and Classic (traditional). Smooth gameplay animations (togglable).
- **Player Stats** — Track solve times, streaks, completion rates, and detailed hint usage with per-difficulty leaderboards.
- **Save & Bookmark** — Save in-progress puzzles, bookmark favorites, and export/import all your data as JSON.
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
Raise them in the Xcode projects' `*_DEPLOYMENT_TARGET` and the `Podfile`s.

## Project Structure

```
sudoku/
├── packages/
│   └── sudoku_core/          # Pure Dart — all game logic
│       ├── lib/src/
│       │   ├── models/       # Board, Cell, Puzzle, Move, Difficulty
│       │   ├── generator/    # Puzzle generation with difficulty targeting
│       │   ├── solver/       # 27 solving strategies + backtracking
│       │   ├── hint/         # Multi-layer hint engine
│       │   └── stats/        # Stats, persistence, data export
│       └── test/
├── apps/
│   ├── flutter_app/          # Flutter UI (all platforms)
│   └── cli/                  # Terminal app (TUI + classic modes)
├── PROJECT_SCOPE.md
└── PLAN.md
```

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.50+)
- [Dart SDK](https://dart.dev/get-dart) (3.14+, included with Flutter)
- For Android builds: a JDK that Gradle 9.5 supports (17 through 25; Android Studio's bundled JDK works)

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
fall back to the debug key, which Play rejects.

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
# Core logic tests
cd packages/sudoku_core
dart test

# Flutter app tests
cd apps/flutter_app
flutter test
```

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

Zero data collection. No accounts, no telemetry, no third-party scripts. Everything runs locally on your device.

## License

[GPLv3](LICENSE)
