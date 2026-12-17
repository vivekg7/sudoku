import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sudoku_core/sudoku_core.dart';

import 'json_file_store.dart';

/// Preset accent colors for the app theme.
enum AppColor {
  blue(Color(0xFF1565C0), 'Blue'),
  indigo(Color(0xFF3949AB), 'Indigo'),
  teal(Color(0xFF00695C), 'Teal'),
  green(Color(0xFF2E7D32), 'Green'),
  purple(Color(0xFF6A1B9A), 'Purple'),
  rose(Color(0xFFC2185B), 'Rose'),
  orange(Color(0xFFE65100), 'Orange'),
  red(Color(0xFFC62828), 'Red'),
  slate(Color(0xFF546E7A), 'Slate');

  final Color seed;
  final String label;
  const AppColor(this.seed, this.label);
}

/// Maximum hint depth available to the player.
enum HintLimit {
  /// Hints are completely disabled.
  disabled(0, 'Disabled', 'No hints available'),

  /// Only nudge hints (e.g. "Look for 3 in box 4").
  nudgeOnly(1, 'Nudge only', 'Direction nudge'),

  /// Nudge + strategy hints (e.g. "Try X-Wing on rows 2 and 7").
  upToStrategy(2, 'Up to strategy', 'Nudge + strategy name'),

  /// All three layers: nudge, strategy, and exact answer.
  all(3, 'All hints', 'Nudge + strategy + answer');

  /// Maximum hint layer (1 = nudge, 2 = strategy, 3 = answer, 0 = none).
  final int maxLayer;
  final String label;
  final String description;
  const HintLimit(this.maxLayer, this.label, this.description);
}

/// Individual visual-aid toggles - replaces the old tiered AssistLevel.
class AssistToggles {
  final bool highlightRelated;
  final bool highlightSameDigit;
  final bool showConflicts;
  final bool showRemainingCount;
  final bool autoRemoveCandidates;
  final bool autoFillNotes;

  const AssistToggles({
    this.highlightRelated = true,
    this.highlightSameDigit = true,
    this.showConflicts = true,
    this.showRemainingCount = true,
    this.autoRemoveCandidates = false,
    this.autoFillNotes = true,
  });

  static const allOn = AssistToggles();
  static const allOff = AssistToggles(
    highlightRelated: false,
    highlightSameDigit: false,
    showConflicts: false,
    showRemainingCount: false,
    autoRemoveCandidates: false,
    autoFillNotes: false,
  );

  /// Derived label for stats: none, full, or custom.
  String get statsLabel {
    final core = [
      highlightRelated,
      highlightSameDigit,
      showConflicts,
      showRemainingCount,
    ];
    if (core.every((t) => !t) && !autoRemoveCandidates) return 'none';
    if (core.every((t) => t) && !autoRemoveCandidates) return 'full';
    return 'custom';
  }

  AssistToggles copyWith({
    bool? highlightRelated,
    bool? highlightSameDigit,
    bool? showConflicts,
    bool? showRemainingCount,
    bool? autoRemoveCandidates,
    bool? autoFillNotes,
  }) => AssistToggles(
    highlightRelated: highlightRelated ?? this.highlightRelated,
    highlightSameDigit: highlightSameDigit ?? this.highlightSameDigit,
    showConflicts: showConflicts ?? this.showConflicts,
    showRemainingCount: showRemainingCount ?? this.showRemainingCount,
    autoRemoveCandidates: autoRemoveCandidates ?? this.autoRemoveCandidates,
    autoFillNotes: autoFillNotes ?? this.autoFillNotes,
  );

  Map<String, dynamic> toJson() => {
    'highlightRelated': highlightRelated,
    'highlightSameDigit': highlightSameDigit,
    'showConflicts': showConflicts,
    'showRemainingCount': showRemainingCount,
    'autoRemoveCandidates': autoRemoveCandidates,
    'autoFillNotes': autoFillNotes,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AssistToggles &&
          highlightRelated == other.highlightRelated &&
          highlightSameDigit == other.highlightSameDigit &&
          showConflicts == other.showConflicts &&
          showRemainingCount == other.showRemainingCount &&
          autoRemoveCandidates == other.autoRemoveCandidates &&
          autoFillNotes == other.autoFillNotes;

  @override
  int get hashCode => Object.hash(
    highlightRelated,
    highlightSameDigit,
    showConflicts,
    showRemainingCount,
    autoRemoveCandidates,
    autoFillNotes,
  );

  factory AssistToggles.fromJson(Map<String, dynamic> json) {
    bool read(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    return AssistToggles(
      highlightRelated: read('highlightRelated', true),
      highlightSameDigit: read('highlightSameDigit', true),
      showConflicts: read('showConflicts', true),
      showRemainingCount: read('showRemainingCount', true),
      autoRemoveCandidates: read('autoRemoveCandidates', false),
      autoFillNotes: read('autoFillNotes', true),
    );
  }
}

/// Board layout style.
enum BoardLayout {
  circular('Circular', 'Circular cells with tick-mark grid lines'),
  classic('Classic', 'Traditional rectangular grid with borders');

  final String label;
  final String description;
  const BoardLayout(this.label, this.description);
}

/// App theme mode - extends Flutter's ThemeMode with AMOLED support.
enum AppThemeMode {
  system,
  light,
  dark,
  amoled;

  /// Maps to Flutter's [ThemeMode] for [MaterialApp].
  ThemeMode get flutterThemeMode => switch (this) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.amoled => ThemeMode.dark,
  };

  bool get isAmoled => this == AppThemeMode.amoled;
}

/// Persists user preferences to a local JSON file.
class SettingsService extends ChangeNotifier {
  static const fileName = 'sudoku_settings.json';

  /// Version of the JSON layout written by [toJson]. 1 had no version
  /// field; 2 added it.
  static const schemaVersion = 2;

  late final JsonFileStore _file;

  AppThemeMode _appThemeMode = AppThemeMode.system;
  AppColor _appColor = AppColor.blue;
  bool _quotesEnabled = true;
  HintLimit _hintLimit = HintLimit.all;
  bool _showTimer = true;
  bool _notesEnabled = true;
  AssistToggles _assistToggles = AssistToggles.allOn;
  BoardLayout _boardLayout = BoardLayout.circular;
  bool _animationsEnabled = true;
  double _highlightStrength = defaultHighlightStrength;

  /// The middle of the highlight strength range: the built-in tints.
  static const double defaultHighlightStrength = 0.5;

  AppThemeMode get appThemeMode => _appThemeMode;
  AppColor get appColor => _appColor;
  bool get quotesEnabled => _quotesEnabled;
  HintLimit get hintLimit => _hintLimit;
  bool get showTimer => _showTimer;
  bool get notesEnabled => _notesEnabled;
  AssistToggles get assistToggles => _assistToggles;
  BoardLayout get boardLayout => _boardLayout;
  bool get animationsEnabled => _animationsEnabled;

  /// How strongly the board tints related cells and same digits, 0
  /// (subtle) to 1 (strong); see `SudokuColors.highlightStrength`.
  double get highlightStrength => _highlightStrength;

  /// Loads preferences from [directory] (the app documents directory by
  /// default).
  Future<void> init({Directory? directory}) async {
    _file = JsonFileStore(
      directory ?? await getApplicationDocumentsDirectory(),
      fileName,
    );
    final json = await _file.load((json) => json);
    if (json != null) _apply(json);
  }

  /// The settings file, if it could not be read at startup and was set
  /// aside.
  List<String> get quarantinedFiles => [?_file.quarantinedPath];

  /// Completes when every pending write has reached disk.
  Future<void> flush() => _file.flush();

  void setThemeMode(AppThemeMode mode) {
    if (_appThemeMode == mode) return;
    _appThemeMode = mode;
    notifyListeners();
    _save();
  }

  void setAppColor(AppColor color) {
    if (_appColor == color) return;
    _appColor = color;
    notifyListeners();
    _save();
  }

  void setQuotesEnabled(bool enabled) {
    if (_quotesEnabled == enabled) return;
    _quotesEnabled = enabled;
    notifyListeners();
    _save();
  }

  void setHintLimit(HintLimit limit) {
    if (_hintLimit == limit) return;
    _hintLimit = limit;
    notifyListeners();
    _save();
  }

  void setAssistToggles(AssistToggles toggles) {
    if (_assistToggles == toggles) return;
    _assistToggles = toggles;
    notifyListeners();
    _save();
  }

  void setNotesEnabled(bool enabled) {
    if (_notesEnabled == enabled) return;
    _notesEnabled = enabled;
    notifyListeners();
    _save();
  }

  void setShowTimer(bool show) {
    if (_showTimer == show) return;
    _showTimer = show;
    notifyListeners();
    _save();
  }

  void setBoardLayout(BoardLayout layout) {
    if (_boardLayout == layout) return;
    _boardLayout = layout;
    notifyListeners();
    _save();
  }

  void setAnimationsEnabled(bool enabled) {
    if (_animationsEnabled == enabled) return;
    _animationsEnabled = enabled;
    notifyListeners();
    _save();
  }

  void setHighlightStrength(double strength) {
    final clamped = strength.clamp(0.0, 1.0);
    if (_highlightStrength == clamped) return;
    _highlightStrength = clamped;
    notifyListeners();
    _save();
  }

  /// Replaces every preference with the values in [json] (from an
  /// import), using defaults for anything missing or unrecognised.
  Future<void> applyJson(Map<String, dynamic> json) async {
    _apply(json);
    notifyListeners();
    await _file.write(toJson());
  }

  /// Reads preferences leniently: an unknown or mistyped value falls back to
  /// its default without affecting the others.
  void _apply(Map<String, dynamic> json) {
    _appThemeMode =
        enumByNameOrNull(AppThemeMode.values, json['themeMode']) ??
        AppThemeMode.system;
    _appColor =
        enumByNameOrNull(AppColor.values, json['appColor']) ?? AppColor.blue;
    _quotesEnabled = _bool(json['quotesEnabled'], true);
    _showTimer = _bool(json['showTimer'], true);
    _notesEnabled = _bool(json['notesEnabled'], true);
    final toggles = json['assistToggles'];
    _assistToggles = toggles is Map<String, dynamic>
        ? AssistToggles.fromJson(toggles)
        : AssistToggles.allOn;
    _hintLimit =
        enumByNameOrNull(HintLimit.values, json['hintLimit']) ?? HintLimit.all;
    _boardLayout =
        enumByNameOrNull(BoardLayout.values, json['boardLayout']) ??
        BoardLayout.circular;
    _animationsEnabled = _bool(json['animationsEnabled'], true);
    final strength = json['highlightStrength'];
    _highlightStrength = strength is num && strength.isFinite
        ? strength.toDouble().clamp(0.0, 1.0)
        : defaultHighlightStrength;
  }

  static bool _bool(Object? value, bool fallback) =>
      value is bool ? value : fallback;

  /// All preferences as JSON, as stored on disk and in exports.
  Map<String, dynamic> toJson() => {
    'version': schemaVersion,
    'themeMode': _appThemeMode.name,
    'appColor': _appColor.name,
    'quotesEnabled': _quotesEnabled,
    'showTimer': _showTimer,
    'notesEnabled': _notesEnabled,
    'assistToggles': _assistToggles.toJson(),
    'hintLimit': _hintLimit.name,
    'boardLayout': _boardLayout.name,
    'animationsEnabled': _animationsEnabled,
    'highlightStrength': _highlightStrength,
  };

  // Setters fire and forget: the file store serializes and coalesces writes
  // and never throws.
  void _save() => unawaited(_file.write(toJson()));
}
