import 'package:material_ui/material_ui.dart';
import 'package:sudoku_core/sudoku_core.dart';

import '../services/settings_service.dart';
import '../state/game_state.dart';
import '../theme/app_theme.dart';

/// Everything a [CellWidget] draws, as a value. [BoardWidget] compares these
/// to rebuild only the cells that changed.
@immutable
class CellViewData {
  final int row;
  final int col;

  /// 0 when empty.
  final int value;
  final bool isGiven;

  /// The cell's pencil marks as a [CandidateSet] bitmask; 0 when filled.
  final int candidateBits;
  final bool isSelected;
  final bool isRelated;
  final bool sameValue;
  final bool isConflict;
  final bool isHintPlacement;
  final bool isHintInvolved;

  /// The board-wide highlighted digit, set only when it is one of this
  /// cell's notes.
  final int? highlightedDigit;

  /// The player's color mark: 0 for none, else 1 to [Puzzle.colorCount].
  final int colorMark;

  const CellViewData({
    required this.row,
    required this.col,
    required this.value,
    required this.isGiven,
    required this.candidateBits,
    required this.isSelected,
    required this.isRelated,
    required this.sameValue,
    required this.isConflict,
    required this.isHintPlacement,
    required this.isHintInvolved,
    required this.highlightedDigit,
    this.colorMark = 0,
  });

  bool get isFilled => value != 0;

  @override
  bool operator ==(Object other) =>
      other is CellViewData &&
      other.row == row &&
      other.col == col &&
      other.value == value &&
      other.isGiven == isGiven &&
      other.candidateBits == candidateBits &&
      other.isSelected == isSelected &&
      other.isRelated == isRelated &&
      other.sameValue == sameValue &&
      other.isConflict == isConflict &&
      other.isHintPlacement == isHintPlacement &&
      other.isHintInvolved == isHintInvolved &&
      other.highlightedDigit == highlightedDigit &&
      other.colorMark == colorMark;

  @override
  int get hashCode => Object.hash(
    row,
    col,
    value,
    isGiven,
    candidateBits,
    isSelected,
    isRelated,
    sameValue,
    isConflict,
    isHintPlacement,
    isHintInvolved,
    highlightedDigit,
    colorMark,
  );

  /// What a screen reader says for this cell, e.g. "Row 3, column 5, 7,
  /// given" or "Row 1, column 2, empty, notes 1 4 9".
  String get semanticLabel {
    final parts = <String>['Row ${row + 1}, column ${col + 1}'];
    if (isFilled) {
      parts.add('$value');
      if (isGiven) parts.add('given');
    } else {
      parts.add('empty');
      final notes = CandidateSet(candidateBits);
      if (notes.isNotEmpty) parts.add('notes ${notes.join(' ')}');
    }
    if (colorMark != 0) {
      parts.add('marked ${SudokuColors.colorMarkNames[colorMark - 1]}');
    }
    if (isConflict) parts.add('conflict');
    if (isHintPlacement) {
      parts.add('hint answer');
    } else if (isHintInvolved) {
      parts.add('part of hint');
    }
    return parts.join(', ');
  }
}

class CellWidget extends StatelessWidget {
  final CellViewData data;
  final GameState gameState;
  final BoardLayout boardLayout;
  final bool animationsEnabled;

  const CellWidget({
    super.key,
    required this.data,
    required this.gameState,
    required this.boardLayout,
    this.animationsEnabled = false,
  });

  int get row => data.row;
  int get col => data.col;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final sudokuColors = Theme.of(context).extension<SudokuColors>()!;

    final bgColor = _backgroundColor(colorScheme, sudokuColors);
    // A selected cell normally shows the selection color; a colored one
    // keeps its color and shows the selection as a ring instead, so the
    // player sees the color they just painted.
    final selectionRing = data.isSelected && data.colorMark != 0 && !_hintShown
        ? Border.all(color: colorScheme.primary, width: 2.5)
        : null;

    final content = data.isFilled
        ? _buildValue(colorScheme)
        : _buildCandidates(colorScheme);

    final bgDuration = animationsEnabled
        ? const Duration(milliseconds: 200)
        : Duration.zero;

    Widget cellWidget = boardLayout == BoardLayout.circular
        ? Padding(
            padding: const EdgeInsets.all(2),
            child: AnimatedContainer(
              duration: bgDuration,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
              foregroundDecoration: selectionRing == null
                  ? null
                  : BoxDecoration(
                      border: selectionRing,
                      shape: BoxShape.circle,
                    ),
              child: content,
            ),
          )
        : AnimatedContainer(
            duration: bgDuration,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: bgColor,
              border: _cellBorder(sudokuColors),
            ),
            foregroundDecoration: selectionRing == null
                ? null
                : BoxDecoration(border: selectionRing),
            child: content,
          );

    // Conflict flash: brief scale pulse when cell enters conflict.
    if (animationsEnabled && data.isConflict && !data.isGiven) {
      cellWidget = TweenAnimationBuilder<double>(
        tween: Tween(begin: 1.08, end: 1.0),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        builder: (context, s, child) => Transform.scale(scale: s, child: child),
        child: cellWidget,
      );
    }

    final canErase = data.isFilled && !data.isGiven;
    return Semantics(
      container: true,
      button: true,
      selected: data.isSelected,
      label: data.semanticLabel,
      onLongPressHint: canErase ? 'erase' : null,
      child: GestureDetector(
        onTap: () => gameState.selectCell(row, col),
        onLongPress: () => _eraseCell(),
        child: ExcludeSemantics(child: cellWidget),
      ),
    );
  }

  void _eraseCell() {
    gameState.clearCellAt(row, col);
  }

  bool get _hintShown => data.isHintPlacement || data.isHintInvolved;

  Color _backgroundColor(ColorScheme colorScheme, SudokuColors sudokuColors) {
    if (data.isHintPlacement) return sudokuColors.hintPlacement;
    if (data.isHintInvolved) return sudokuColors.hintInvolved;
    if (data.isConflict && data.isSelected) {
      return sudokuColors.conflictSelected;
    }
    // The player's own marks come before the automatic highlights.
    if (data.colorMark != 0) {
      return sudokuColors.colorMarks[data.colorMark - 1];
    }
    if (data.isSelected) return colorScheme.primaryContainer;
    if (data.isConflict) return sudokuColors.conflict;

    if (data.sameValue) {
      return colorScheme.primaryContainer.withValues(
        alpha: sudokuColors.sameDigitAlpha,
      );
    }
    if (data.isRelated) {
      return colorScheme.surfaceContainerHighest.withValues(
        alpha: sudokuColors.relatedAlpha,
      );
    }
    return colorScheme.surface;
  }

  Border _cellBorder(SudokuColors sudokuColors) {
    final thin = BorderSide(color: sudokuColors.gridThin, width: 0.5);
    final thick = BorderSide(color: sudokuColors.gridThick, width: 1.5);

    return Border(
      top: row % 3 == 0 ? thick : thin,
      left: col % 3 == 0 ? thick : thin,
      bottom: row == 8 ? thick : BorderSide.none,
      right: col == 8 ? thick : BorderSide.none,
    );
  }

  Widget _buildValue(ColorScheme colorScheme) {
    final color = data.isConflict
        ? colorScheme.error
        : data.isGiven
        ? colorScheme.onSurface
        : colorScheme.primary;

    final textWidget = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${data.value}',
          style: TextStyle(
            fontSize: 32,
            fontWeight: data.isGiven ? FontWeight.w400 : FontWeight.w300,
            color: color,
          ),
        ),
      ),
    );

    if (!animationsEnabled || data.isGiven) return textWidget;

    return TweenAnimationBuilder<double>(
      key: ValueKey('${row}_${col}_${data.value}'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Transform.scale(
        scale: 0.5 + 0.5 * t,
        child: Opacity(opacity: t, child: child),
      ),
      child: textWidget,
    );
  }

  Widget _buildCandidates(ColorScheme colorScheme) {
    final candidates = CandidateSet(data.candidateBits);
    if (candidates.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.all(1),
      child: Column(
        children: [
          for (var r = 0; r < 3; r++)
            Expanded(
              child: Row(
                children: [
                  for (var c = 0; c < 3; c++)
                    Expanded(
                      child: Center(
                        child: _candidateDigit(
                          r * 3 + c + 1,
                          candidates,
                          colorScheme,
                          data.highlightedDigit,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _candidateDigit(
    int digit,
    CandidateSet candidates,
    ColorScheme colorScheme,
    int? highlightedDigit,
  ) {
    if (!candidates.contains(digit)) return const SizedBox.shrink();
    final isHighlighted = highlightedDigit == digit;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '$digit',
        style: TextStyle(
          fontSize: 10,
          fontWeight: isHighlighted ? FontWeight.w700 : null,
          color: isHighlighted
              ? colorScheme.primary
              : colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
