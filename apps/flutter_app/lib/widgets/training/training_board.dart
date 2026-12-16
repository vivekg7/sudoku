import 'package:material_ui/material_ui.dart';

/// How one cell of a [TrainingBoard] looks.
class TrainingCell {
  final Color? background;

  /// The cell's content; see [BoardDigit] and [CandidateMarks].
  final Widget? child;

  /// What a screen reader says after the position, e.g. "7" or "empty".
  final String description;

  final bool selected;

  const TrainingCell({
    this.background,
    this.child,
    this.description = 'empty',
    this.selected = false,
  });
}

/// A 9x9 board for the training games and their results.
///
/// Cells are described by [cellAt]; the board draws the box lines, sizes
/// itself to the largest square that fits (up to [maxSize]) and gives each
/// cell a "row r, column c" label for screen readers.
class TrainingBoard extends StatelessWidget {
  final TrainingCell Function(int row, int col) cellAt;

  /// Tap handler; cells are only tappable when this is set and
  /// [isTappable] allows them.
  final void Function(int row, int col)? onCellTap;
  final bool Function(int row, int col)? isTappable;

  /// The keyboard cursor, outlined.
  final (int, int)? cursor;

  /// Thinner lines for the small boards on results screens.
  final bool compact;

  final double maxSize;

  const TrainingBoard({
    super.key,
    required this.cellAt,
    this.onCellTap,
    this.isTappable,
    this.cursor,
    this.compact = false,
    this.maxSize = 400,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final thin = BorderSide(
      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
      width: 0.5,
    );
    final thick = compact
        ? BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.5),
            width: 1.0,
          )
        : BorderSide(color: colorScheme.outline, width: 1.5);

    Widget buildCell(int row, int col) {
      final cell = cellAt(row, col);
      final tappable =
          onCellTap != null && (isTappable?.call(row, col) ?? true);
      final isCursor = cursor == (row, col);
      return Semantics(
        label: 'Row ${row + 1}, column ${col + 1}, ${cell.description}',
        button: tappable,
        selected: cell.selected,
        excludeSemantics: true,
        onTap: tappable ? () => onCellTap!(row, col) : null,
        child: GestureDetector(
          onTap: tappable ? () => onCellTap!(row, col) : null,
          child: Container(
            decoration: BoxDecoration(
              color: cell.background ?? colorScheme.surface,
              border: Border(
                top: row % 3 == 0 ? thick : thin,
                left: col % 3 == 0 ? thick : thin,
                bottom: row == 8 ? thick : BorderSide.none,
                right: col == 8 ? thick : BorderSide.none,
              ),
            ),
            foregroundDecoration: isCursor
                ? BoxDecoration(
                    border: Border.all(color: colorScheme.primary, width: 2),
                  )
                : null,
            child: cell.child,
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxSize, maxHeight: maxSize),
      child: Padding(
        padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
        child: AspectRatio(
          aspectRatio: 1,
          child: Column(
            children: [
              for (var row = 0; row < 9; row++)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var col = 0; col < 9; col++)
                        Expanded(child: buildCell(row, col)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A placed digit, scaled to fill its cell — so it grows with the board,
/// and large text settings can't push it outside the grid.
class BoardDigit extends StatelessWidget {
  final int value;
  final TextStyle style;

  const BoardDigit(this.value, {super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(child: Text('$value', style: style)),
    );
  }
}

/// Pencil marks: [digits] laid out in a 3x3 grid by value, each styled by
/// [styleFor] (null for the default style).
class CandidateMarks extends StatelessWidget {
  final Set<int> digits;
  final TextStyle? Function(int digit)? styleFor;

  const CandidateMarks({super.key, required this.digits, this.styleFor});

  @override
  Widget build(BuildContext context) {
    final fallback = TextStyle(
      fontSize: 9,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
    );
    return Padding(
      padding: const EdgeInsets.all(1),
      child: Column(
        children: [
          for (var r = 0; r < 3; r++)
            Expanded(
              child: Row(
                children: [
                  for (var c = 0; c < 3; c++)
                    Expanded(child: _mark(r * 3 + c + 1, fallback)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _mark(int digit, TextStyle fallback) {
    if (!digits.contains(digit)) return const SizedBox.shrink();
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('$digit', style: fallback.merge(styleFor?.call(digit))),
      ),
    );
  }
}

/// Lists pencil marks for a screen reader, e.g. "candidates 1, 4, 7".
String describeCandidates(Set<int> digits) {
  if (digits.isEmpty) return 'no candidates';
  final sorted = digits.toList()..sort();
  return 'candidates ${sorted.join(', ')}';
}
