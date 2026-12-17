import 'package:material_ui/material_ui.dart';

import '../services/settings_service.dart';
import '../state/game_state.dart';
import '../theme/app_theme.dart';
import 'cell_widget.dart';

/// The 9x9 playing board.
///
/// Every game state change rebuilds the board, but only cells whose
/// [CellViewData] changed are rebuilt: unchanged cells keep the same widget
/// instance, which Flutter skips. Board-wide lookups (conflicts, hint cells,
/// the highlighted digit) are computed once per build instead of per cell.
class BoardWidget extends StatefulWidget {
  final GameState gameState;
  final BoardLayout boardLayout;
  final bool animationsEnabled;

  const BoardWidget({
    super.key,
    required this.gameState,
    required this.boardLayout,
    this.animationsEnabled = false,
  });

  @override
  State<BoardWidget> createState() => _BoardWidgetState();
}

class _BoardWidgetState extends State<BoardWidget> {
  final List<CellViewData?> _data = List.filled(81, null);
  final List<Widget?> _cells = List.filled(81, null);

  @override
  void didUpdateWidget(BoardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameState != widget.gameState ||
        oldWidget.boardLayout != widget.boardLayout ||
        oldWidget.animationsEnabled != widget.animationsEnabled) {
      _data.fillRange(0, 81, null);
    }
  }

  @override
  Widget build(BuildContext context) {
    _updateCells();
    // Stretch so every cell fills its square, even an empty one.
    final board = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < 9; r++)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < 9; c++) Expanded(child: _cells[r * 9 + c]!),
              ],
            ),
          ),
      ],
    );

    return Semantics(
      container: true,
      label: 'Sudoku board',
      explicitChildNodes: true,
      child: AspectRatio(
        aspectRatio: 1.0,
        child: widget.boardLayout == BoardLayout.circular
            ? Stack(
                fit: StackFit.expand,
                children: [
                  board,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _GridLinesPainter(
                          colors: Theme.of(context).extension<SudokuColors>()!,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : board,
      ),
    );
  }

  /// Rebuilds the view data for all 81 cells and replaces the widgets of
  /// the cells whose data changed.
  void _updateCells() {
    final gs = widget.gameState;
    final puzzle = gs.puzzle!;
    final toggles = gs.assistToggles;
    final conflicts = toggles.showConflicts
        ? gs.conflicts
        : const <(int, int)>{};
    final placements = gs.hintPlacementCells;
    final involved = gs.hintInvolvedCells;
    final highlightedDigit = toggles.highlightSameDigit
        ? _highlightedDigit(gs)
        : null;

    for (var r = 0; r < 9; r++) {
      for (var c = 0; c < 9; c++) {
        final cell = puzzle.board.getCell(r, c);
        final candidates = cell.isFilled ? 0 : cell.candidates.bits;
        final data = CellViewData(
          row: r,
          col: c,
          value: cell.value,
          isGiven: cell.isGiven,
          candidateBits: candidates,
          isSelected: gs.isSelected(r, c),
          isRelated: gs.isRelatedToSelected(r, c),
          sameValue: gs.hasSameValueAsSelected(r, c),
          isConflict: conflicts.contains((r, c)),
          isHintPlacement: placements.contains((r, c)),
          isHintInvolved: involved.contains((r, c)),
          // Only matters when it is one of this cell's notes.
          highlightedDigit:
              highlightedDigit != null &&
                  (candidates & (1 << highlightedDigit)) != 0
              ? highlightedDigit
              : null,
          colorMark: puzzle.colorAt(r, c),
        );
        final i = r * 9 + c;
        if (data == _data[i]) continue;
        _data[i] = data;
        _cells[i] = CellWidget(
          key: ValueKey(i),
          data: data,
          gameState: gs,
          boardLayout: widget.boardLayout,
          animationsEnabled: widget.animationsEnabled,
        );
      }
    }
  }

  /// The digit highlighted across the board: the active number-first digit,
  /// or the value of the selected cell.
  static int? _highlightedDigit(GameState gs) {
    if (gs.activeNumber != null) return gs.activeNumber;
    final sr = gs.selectedRow;
    final sc = gs.selectedCol;
    if (sr == null || sc == null) return null;
    final v = gs.puzzle!.board.getCell(sr, sc).value;
    return v != 0 ? v : null;
  }
}

class _GridLinesPainter extends CustomPainter {
  final SudokuColors colors;

  _GridLinesPainter({required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final cellSize = size.width / 9;
    final tickLen = cellSize * 0.25;

    // --- Thin tick marks between adjacent cells (not at box boundaries) ---
    final thinPaint = Paint()
      ..color = colors.gridThin
      ..strokeWidth = 0.5;

    // Horizontal marks between vertically adjacent cells (at row boundaries).
    // Skip box boundaries at rows 3 and 6.
    for (final r in [1, 2, 4, 5, 7, 8]) {
      final y = r * cellSize;
      // One mark centered between each pair of horizontally adjacent cells.
      for (var c = 0; c < 9; c++) {
        final midX = (c + 0.5) * cellSize;
        canvas.drawLine(
          Offset(midX - tickLen, y),
          Offset(midX + tickLen, y),
          thinPaint,
        );
      }
    }

    // Vertical marks between horizontally adjacent cells (at column boundaries).
    // Skip box boundaries at cols 3 and 6.
    for (final c in [1, 2, 4, 5, 7, 8]) {
      final x = c * cellSize;
      // One mark centered between each pair of vertically adjacent cells.
      for (var r = 0; r < 9; r++) {
        final midY = (r + 0.5) * cellSize;
        canvas.drawLine(
          Offset(x, midY - tickLen),
          Offset(x, midY + tickLen),
          thinPaint,
        );
      }
    }

    // --- Thick box divider lines (internal only, no outer border) ---
    final thickPaint = Paint()
      ..color = colors.gridThick
      ..strokeWidth = 1.5;

    for (final col in [3, 6]) {
      final x = col * cellSize;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), thickPaint);
    }

    for (final row in [3, 6]) {
      final y = row * cellSize;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), thickPaint);
    }
  }

  @override
  bool shouldRepaint(_GridLinesPainter oldDelegate) =>
      colors.gridThick != oldDelegate.colors.gridThick ||
      colors.gridThin != oldDelegate.colors.gridThin;
}
