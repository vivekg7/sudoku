# Sudoku CLI

Play Sudoku in the terminal with full solving engine, progressive hints, and stats tracking.

## Quick Start

```bash
# Run directly
dart run bin/cli.dart

# With a specific difficulty (beginner, easy, medium, hard, expert, master)
dart run bin/cli.dart -d medium

# Print the version
dart run bin/cli.dart --version

# Compile to a standalone binary (builds for your current OS and architecture only)
dart compile exe bin/cli.dart -o sudoku
./sudoku -d easy
```

## Cross-Compiling for Other Platforms

`dart compile exe` builds for your current OS and architecture only. To build for other Linux targets, use Docker (with QEMU for ARM emulation):

```bash
# Linux x86_64
docker run --rm -v "$PWD":/app -w /app dart:stable dart compile exe bin/cli.dart -o sudoku-linux-x86_64

# Linux ARM64 (e.g. Raspberry Pi 4/5, ARM servers)
docker run --rm --platform linux/arm64 -v "$PWD":/app -w /app dart:stable dart compile exe bin/cli.dart -o sudoku-linux-arm64

# Linux ARM32 (e.g. Raspberry Pi Zero/3)
docker run --rm --platform linux/arm/v7 -v "$PWD":/app -w /app dart:stable dart compile exe bin/cli.dart -o sudoku-linux-arm32
```

For macOS, you'll need to compile natively on the target architecture — Docker can't produce macOS binaries.

## Publishing to Homebrew

1. Compile the binary and create a GitHub release with the binary attached.
2. Create a tap repo (e.g. `your-username/homebrew-sudoku`) with a formula file `sudoku.rb`:

```ruby
class Sudoku < Formula
  desc "Play Sudoku in the terminal with hints and stats"
  homepage "https://github.com/vivekg7/sudoku"
  url "https://github.com/vivekg7/sudoku/releases/download/v1.0.0/sudoku-macos-arm64.tar.gz"
  sha256 "YOUR_SHA256_HERE"

  def install
    bin.install "sudoku"
  end
end
```

3. Users install with: `brew install your-username/sudoku/sudoku`

Generate the sha256 with `shasum -a 256 sudoku-macos-arm64.tar.gz`.

## TUI Mode (default)

The default mode uses raw keyboard input — no Enter key needed. The board renders with ANSI colors: given cells and user-filled cells have distinct backgrounds, the selected cell is highlighted, and selecting a filled cell bolds all matching digits on the board.

The TUI runs on the terminal's alternate screen, like `less` or `vim`, so your terminal and its scrollback are back as they were when you quit — however you quit, including Ctrl-C, `kill`, or a crash. Frames redraw in place and follow window resizes. The plain board fits a standard 80 x 24 window; the candidate view needs about 60 x 40, and in a smaller window the plain board is shown instead with a note. Below the minimum you get a "terminal too small" message until you enlarge the window.

### Key Bindings

| Key                    | Action                                                       |
| ---------------------- | ------------------------------------------------------------ |
| Arrow keys / WASD      | Move cursor                                                  |
| 1-9                    | Place value (or toggle candidate in note mode)               |
| 0 / Backspace / Delete | Clear cell                                                   |
| `n`                    | Toggle note mode (Esc leaves it)                             |
| `f`                    | Fill in all candidates (undoable)                            |
| `c`                    | Toggle candidate display                                     |
| `h`                    | Hint (progressive: nudge → strategy → answer, see below)     |
| `u`                    | Undo                                                         |
| `r`                    | Redo                                                         |
| `p` / Space            | Pause/resume                                                 |
| `x`                    | Reveal solution (with confirmation; not counted as a solve)  |
| `!`                    | Analyze the puzzle (with confirmation; reveals the solution) |
| `q` / Ctrl-C           | Quit (with confirmation; Ctrl-C twice also confirms)         |

When you quit an unfinished game you're asked whether to save it. Three Ctrl-C presses within a second exit immediately.

### Hints

Hints come in three layers with the same deliberate friction as the app, so each one gives you a chance to use what it told you before asking for more:

1. **Nudge** (e.g. _"Look for 3 in box 4"_) — shown straight away.
2. **Strategy** (e.g. _"Try an X-Wing on rows 2 and 7"_) — available 10 seconds after the nudge.
3. **Answer** — available 15 seconds after the strategy, and only after you confirm "Reveal the answer?".

The status line counts down until the next layer is available. Making a move discards the current hint. If a hint needs candidates and you haven't filled them in, they are filled for you as one undoable move.

## Classic Mode (`--classic`)

Line-based input mode, activated with `--classic` or automatically when output is not a TTY (e.g. piped). All commands are case-insensitive. Abbreviations are shown in parentheses.

| Command               | Example     | What it does                                                 |
| --------------------- | ----------- | ------------------------------------------------------------ |
| `go <RC>` (`g`)       | `go 35`     | Select row 3, col 5                                          |
| `set <value>` (`s`)   | `set 7`     | Place 7 at cursor                                            |
| `set <RC> <value>`    | `set 35 7`  | Place 7 at R3C5                                              |
| `<RC> <value>`        | `35 7`      | Shorthand: place 7 at R3C5                                   |
| `clear` (`c`)         | `clear`     | Clear cursor cell                                            |
| `clear <RC>`          | `clear 35`  | Clear cell at R3C5                                           |
| `note <value>` (`n`)  | `note 4`    | Toggle candidate 4 at cursor                                 |
| `note <RC> <value>`   | `note 35 4` | Toggle candidate 4 at R3C5                                   |
| `candidates`          |             | Toggle candidate display                                     |
| `undo` (`u`)          |             | Undo last move                                               |
| `redo` (`r`)          |             | Redo last undone move                                        |
| `hint`                |             | Get a hint (again for more detail, with the TUI's cooldowns) |
| `solve`               |             | Reveal the full solution                                     |
| `timer`               |             | Show elapsed time                                            |
| `pause` / `resume`    |             | Pause or resume timer                                        |
| `stats`               |             | Show game stats                                              |
| `help` (`h`)          |             | Show command help                                            |
| `fill`                |             | Fill in all candidates                                       |
| `analyze`             |             | Analyze the puzzle (ends the game)                           |
| `quit` / `exit` (`q`) |             | Exit (offers to save)                                        |

## Flags

| Flag                   | Short | What it does                                                                          |
| ---------------------- | ----- | ------------------------------------------------------------------------------------- |
| `--classic`            |       | Use classic line-based input mode                                                     |
| `--difficulty <level>` | `-d`  | Start a game at this difficulty (beginner, easy, medium, hard, expert, master)        |
| `--import <string>`    |       | Play a puzzle given as 81 cells, row by row: 1-9 for givens, `0` or `.` for empty     |
| `--load <file>`        | `-l`  | Load a saved game from a JSON file                                                    |
| `--save-file <file>`   | `-s`  | Save games here instead of `save.json` in the data directory                          |
| `--stats`              |       | View accumulated stats and exit                                                       |
| `--pdf <file>`         |       | Generate printable puzzles into a PDF and exit (difficulty from `-d`, default medium) |
| `--count <n>`          |       | Number of puzzles in the PDF, 1-20 (default 6)                                        |
| `--[no-]hints`         |       | Include solve-order hint pages in the PDF (default on)                                |
| `--rough-grid`         |       | Add a rough-work grid under each PDF puzzle                                           |
| `--[no-]quotes`        |       | Include quotes in the PDF (default on)                                                |
| `--version`            |       | Show the version and exit                                                             |
| `--help`               | `-h`  | Show usage and exit                                                                   |

`--import` ignores whitespace, so a grid pasted over several lines works. It rejects anything that isn't a proper sudoku — wrong length, other characters, givens that clash, no solution or more than one — with a message saying why.

The PDF layout comes from the shared `packages/sudoku_pdf` package, so a PDF from the CLI looks the same as one from the app, and its QR codes open the puzzles in the app. Puzzles are generated in parallel, one per CPU core.

## Where Your Data Lives

Saved games and stats are kept per user, not in the directory you run the CLI from:

| Platform       | Directory                                                           |
| -------------- | ------------------------------------------------------------------- |
| Linux and Unix | `$XDG_DATA_HOME/sudoku`, or `~/.local/share/sudoku` if that's unset |
| macOS          | `~/Library/Application Support/sudoku`                              |
| Windows        | `%APPDATA%\sudoku`                                                  |

It holds `save.json` (one saved game) and `stats.json`. `sudoku --help` prints the exact path. Files are written to a temporary file first and then renamed into place, so a crash mid-save can't leave a half-written file. Saving asks before replacing a different saved game, and finishing a loaded game removes its save. With `--save-file` only the save moves; stats stay in the data directory.

Versions before 1.7 wrote `sudoku_save.json` and `sudoku_save.json_stats.json` into the current directory. When the CLI finds them there it moves them into the data directory and tells you; if the data directory already has a file of that kind, the old one is left alone.

## Releasing

The version `--version` prints lives in `lib/src/version.dart`. Bump it together with `version:` in `apps/flutter_app/pubspec.yaml`; a test fails if the two disagree.
