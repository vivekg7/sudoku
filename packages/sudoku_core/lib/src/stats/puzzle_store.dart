import '../hint/hint.dart';
import '../models/board.dart';
import '../models/candidate_set.dart';
import '../models/difficulty.dart';
import '../models/puzzle.dart';
import '../solver/strategy_type.dart';
import 'json_helpers.dart';

/// An entry in the puzzle store - a saved or bookmarked puzzle.
class PuzzleEntry {
  /// Unique identifier.
  final String id;

  /// The puzzle.
  final Puzzle puzzle;

  /// Whether this puzzle is bookmarked for replay.
  final bool bookmarked;

  /// When the entry was saved.
  final DateTime savedAt;

  /// Elapsed play time in seconds when the game was saved.
  final int elapsedSeconds;

  /// Hints taken, broken down by layer.
  final Map<HintLevel, int> hintsByLevel;

  /// Hints taken, broken down by strategy type.
  final Map<StrategyType, int> hintsByStrategy;

  /// Number of mistakes made.
  final int mistakeCount;

  PuzzleEntry({
    required this.id,
    required this.puzzle,
    this.bookmarked = false,
    this.elapsedSeconds = 0,
    this.hintsByLevel = const {},
    this.hintsByStrategy = const {},
    this.mistakeCount = 0,
    DateTime? savedAt,
  }) : savedAt = savedAt ?? DateTime.now();

  /// Whether the player has put any effort into this entry: time on the
  /// clock, a filled cell, or a hint. A freshly bookmarked replay has none.
  bool get hasProgress =>
      elapsedSeconds > 0 ||
      hintsByLevel.isNotEmpty ||
      puzzle.emptyCellCount < puzzle.totalToFill;

  PuzzleEntry copyWith({
    Puzzle? puzzle,
    bool? bookmarked,
    int? elapsedSeconds,
    Map<HintLevel, int>? hintsByLevel,
    Map<StrategyType, int>? hintsByStrategy,
    int? mistakeCount,
    DateTime? savedAt,
  }) => PuzzleEntry(
    id: id,
    puzzle: puzzle ?? this.puzzle,
    bookmarked: bookmarked ?? this.bookmarked,
    elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
    hintsByLevel: hintsByLevel ?? this.hintsByLevel,
    hintsByStrategy: hintsByStrategy ?? this.hintsByStrategy,
    mistakeCount: mistakeCount ?? this.mistakeCount,
    savedAt: savedAt ?? this.savedAt,
  );

  /// A copy whose puzzle shares no mutable state with this one.
  ///
  /// Hand this to a game screen so play does not silently rewrite the saved
  /// entry before it is saved again.
  PuzzleEntry detached() => copyWith(puzzle: puzzle.copy());

  /// The same puzzle back at its starting position, with the clock, hints
  /// and mistakes cleared, ready to be replayed.
  PuzzleEntry restarted() => PuzzleEntry(
    id: id,
    puzzle: puzzle.restarted(),
    bookmarked: bookmarked,
    savedAt: savedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'initialBoard': puzzle.initialBoard.toFlatString(),
    'solution': puzzle.solution.toFlatString(),
    'currentBoard': puzzle.board.toFlatString(),
    'candidates': puzzle.board.toCandidateBits(),
    'difficulty': puzzle.difficulty.name,
    'bookmarked': bookmarked,
    'savedAt': timestampToJson(savedAt),
    'createdAt': timestampToJson(puzzle.createdAt),
    if (puzzle.quoteId != null) 'quoteId': puzzle.quoteId,
    if (puzzle.hasColors) 'cellColors': puzzle.cellColors,
    if (puzzle.practiceStrategy case final strategy?)
      'practiceStrategy': strategy.name,
    'elapsedSeconds': elapsedSeconds,
    'hintsByLevel': enumCountMapToJson(hintsByLevel),
    'hintsByStrategy': enumCountMapToJson(hintsByStrategy),
    'mistakeCount': mistakeCount,
  };

  /// Reads an entry, tolerating unknown hint levels and strategies (they are
  /// dropped) and missing optional fields.
  ///
  /// Throws [RecordFormatException] when the puzzle itself cannot be
  /// rebuilt: no id, an unknown difficulty, or a malformed board string.
  factory PuzzleEntry.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String) throw const RecordFormatException('Puzzle has no id');
    final difficulty = enumByNameOrNull(Difficulty.values, json['difficulty']);
    if (difficulty == null) {
      throw RecordFormatException('Puzzle $id has an unknown difficulty');
    }
    final initialFlat = _boardString(json['initialBoard'], id);
    final solutionFlat = _boardString(json['solution'], id);
    final currentFlat = json.containsKey('currentBoard')
        ? _boardString(json['currentBoard'], id)
        : initialFlat;
    final initialBoard = Board.fromString(initialFlat);
    final solution = Board.fromString(solutionFlat);

    final rawCandidates = json['candidates'];
    final candidateBits =
        rawCandidates is List &&
            rawCandidates.length == 81 &&
            rawCandidates.every((e) => e is int)
        ? rawCandidates.cast<int>()
        : null;
    final currentBoard = _restoreCurrentBoard(
      initialBoard,
      currentFlat,
      candidateBits,
    );

    final savedAt = timestampFromJson(json['savedAt']);
    final quoteId = json['quoteId'];
    final rawColors = json['cellColors'];
    final cellColors =
        rawColors is List &&
            rawColors.length == 81 &&
            rawColors.every((e) => e is int && e >= 0 && e <= Puzzle.colorCount)
        ? rawColors.cast<int>()
        : null;
    final puzzle = Puzzle(
      initialBoard: initialBoard,
      solution: solution,
      board: currentBoard,
      difficulty: difficulty,
      createdAt: timestampFromJson(json['createdAt']) ?? savedAt,
      quoteId: quoteId is int ? quoteId : null,
      cellColors: cellColors,
      practiceStrategy: enumByNameOrNull(
        StrategyType.values,
        json['practiceStrategy'],
      ),
    );

    return PuzzleEntry(
      id: id,
      puzzle: puzzle,
      bookmarked: json['bookmarked'] as bool? ?? false,
      elapsedSeconds: intOrNull(json['elapsedSeconds']) ?? 0,
      hintsByLevel: enumCountMap(HintLevel.values, json['hintsByLevel']),
      hintsByStrategy: enumCountMap(
        StrategyType.values,
        json['hintsByStrategy'],
      ),
      mistakeCount: intOrNull(json['mistakeCount']) ?? 0,
      savedAt: savedAt,
    );
  }

  static final _boardPattern = RegExp(r'^[0-9.]{81}$');

  static String _boardString(Object? value, String id) {
    if (value is String && _boardPattern.hasMatch(value)) return value;
    throw RecordFormatException('Puzzle $id has a malformed board');
  }

  /// Rebuilds a current board where givens from [initialBoard] are marked
  /// as given and other filled cells are user-entered.
  /// Optionally restores candidate pencil marks from [candidateBits].
  static Board _restoreCurrentBoard(
    Board initialBoard,
    String flat,
    List<int>? candidateBits,
  ) {
    // Start from the givens only; every other cell is filled in below as
    // a user entry so it stays editable.
    final board = initialBoard.clone();

    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        if (initialBoard.getCell(r, c).isGiven) continue;
        final cell = board.getCell(r, c);
        final ch = flat[r * 9 + c];
        final value = ch == '.' ? 0 : int.parse(ch);
        if (value != 0) {
          cell.setValue(value);
        } else if (candidateBits != null) {
          // Keep only bits 1-9; anything else is not a candidate.
          final bits = candidateBits[r * 9 + c] & 0x3FE;
          if (bits != 0) cell.setCandidates(CandidateSet(bits));
        }
      }
    }

    return board;
  }
}

/// Stores saved and bookmarked puzzles.
///
/// The store is bounded so the puzzles file (read in full at startup) stays
/// small: see [maxInProgress] and [maxBookmarks].
class PuzzleStore {
  PuzzleStore();

  /// Version of the JSON layout written by [toJson].
  ///
  /// 1 had no version field; 2 added it along with UTC timestamps.
  static const schemaVersion = 2;

  /// Most in-progress (non-bookmarked) saves kept. Every game left before it
  /// is solved becomes one, so they pile up unattended; beyond a few dozen
  /// the Saved Games list is no longer browsable anyway. At about 1 KB of
  /// JSON each, 50 saves stay near 50 KB. Saving past the limit drops the
  /// oldest save.
  static const maxInProgress = 50;

  /// Most bookmarks kept. Bookmarks are deliberate, so the limit is higher
  /// than [maxInProgress] and reaching it refuses new bookmarks instead of
  /// dropping old ones (see [toggleBookmark]). 100 bookmarks are about
  /// 100 KB.
  static const maxBookmarks = 100;

  final Map<String, PuzzleEntry> _entries = {};

  /// Records that could not be read by [PuzzleStore.fromJson] and were
  /// skipped.
  int skippedRecords = 0;

  /// All stored puzzle entries, newest first.
  List<PuzzleEntry> get entries =>
      _entries.values.toList()..sort((a, b) => b.savedAt.compareTo(a.savedAt));

  /// In-progress puzzles (not solved, not bookmarked), newest first.
  List<PuzzleEntry> get inProgress =>
      entries.where((e) => !e.puzzle.isSolved && !e.bookmarked).toList();

  /// Bookmarked puzzles, newest first.
  List<PuzzleEntry> get bookmarked =>
      entries.where((e) => e.bookmarked).toList();

  /// Whether another bookmark can be added.
  bool get canAddBookmark =>
      _entries.values.where((e) => e.bookmarked).length < maxBookmarks;

  /// Stores [entry] as given, overwriting any entry with the same id.
  ///
  /// Low level: does not apply the storage limits. Games in progress should
  /// use [saveProgress].
  void save(PuzzleEntry entry) {
    _entries[entry.id] = entry;
  }

  /// Saves the progress of a game being played.
  ///
  /// The bookmark belongs to the stored entry, not to the game: a game
  /// resumed from a bookmark stays bookmarked. A snapshot of the puzzle is
  /// stored so later play does not change it until the next save. Drops the
  /// oldest in-progress saves beyond [maxInProgress].
  void saveProgress(PuzzleEntry entry) {
    final existing = _entries[entry.id];
    _entries[entry.id] = entry.copyWith(
      puzzle: entry.puzzle.copy(),
      bookmarked: existing?.bookmarked ?? entry.bookmarked,
    );
    _trimInProgress();
  }

  /// Called when the game for [id] ended (solved or analyzed).
  ///
  /// A plain save is no longer resumable and is removed. A bookmarked entry
  /// is kept and reset to its starting position so it can be replayed.
  void finish(String id) {
    final entry = _entries[id];
    if (entry == null) return;
    if (entry.bookmarked) {
      _entries[id] = entry.restarted();
    } else {
      _entries.remove(id);
    }
  }

  /// Loads a puzzle by id.
  PuzzleEntry? load(String id) => _entries[id];

  /// Removes a puzzle by id.
  void remove(String id) {
    _entries.remove(id);
  }

  /// Toggles the bookmark status of a puzzle.
  ///
  /// Returns false, changing nothing, when adding a bookmark would exceed
  /// [maxBookmarks] or [id] is unknown.
  bool toggleBookmark(String id) {
    final entry = _entries[id];
    if (entry == null) return false;
    if (!entry.bookmarked && !canAddBookmark) return false;
    _entries[id] = entry.copyWith(bookmarked: !entry.bookmarked);
    return true;
  }

  /// Merges [other] into this store by entry id; on a clash the more
  /// recently saved entry wins. Limits are applied afterwards, dropping the
  /// oldest entries. Returns the number of entries added or updated.
  int merge(PuzzleStore other) {
    var changed = 0;
    for (final incoming in other._entries.values) {
      final existing = _entries[incoming.id];
      if (existing == null || incoming.savedAt.isAfter(existing.savedAt)) {
        _entries[incoming.id] = incoming;
        changed++;
      }
    }
    enforceLimits();
    return changed;
  }

  /// Drops the oldest entries beyond [maxInProgress] and [maxBookmarks].
  ///
  /// Normal play never exceeds the bookmark limit; this bounds stores built
  /// from an import or an old file.
  void enforceLimits() {
    _trimInProgress();
    final marks = bookmarked;
    for (final e in marks.skip(maxBookmarks)) {
      _entries.remove(e.id);
    }
  }

  void _trimInProgress() {
    final saves = _entries.values.where((e) => !e.bookmarked).toList()
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    for (final e in saves.skip(maxInProgress)) {
      _entries.remove(e.id);
    }
  }

  Map<String, dynamic> toJson() => {
    'version': schemaVersion,
    'entries': _entries.values.map((e) => e.toJson()).toList(),
  };

  /// Reads a store, skipping (and counting in [skippedRecords]) entries that
  /// cannot be read rather than failing the whole file.
  factory PuzzleStore.fromJson(Map<String, dynamic> json) {
    final store = PuzzleStore();
    final entries = json['entries'];
    if (entries is! List) return store;
    for (final e in entries) {
      try {
        store.save(PuzzleEntry.fromJson(e as Map<String, dynamic>));
      } catch (_) {
        // A bad record (wrong type, unknown enum, malformed board) must not
        // take the rest of the file down with it.
        store.skippedRecords++;
      }
    }
    return store;
  }
}
