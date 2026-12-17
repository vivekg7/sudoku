import 'package:material_ui/material_ui.dart';

import '../services/settings_service.dart';
import '../theme/app_theme.dart';

/// The Settings tile for [SettingsService.highlightStrength]: a slider and a
/// strip of board cells showing the selected, related and same-digit
/// highlights at the slider's strength while it moves.
///
/// The setting is saved when the drag ends, so the whole app does not
/// rebuild its theme on every slider tick.
class HighlightStrengthTile extends StatefulWidget {
  final SettingsService settings;

  const HighlightStrengthTile({super.key, required this.settings});

  @override
  State<HighlightStrengthTile> createState() => _HighlightStrengthTileState();
}

class _HighlightStrengthTileState extends State<HighlightStrengthTile> {
  /// The slider's value while it is being dragged; otherwise null and the
  /// saved setting shows.
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final value = _dragValue ?? widget.settings.highlightStrength;
    final colorScheme = Theme.of(context).colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final colors = Theme.of(context)
        .extension<SudokuColors>()!
        .copyWith(highlightStrength: value);

    return ListTile(
      leading: const Icon(Icons.highlight_outlined),
      title: const Text('Highlight strength'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Raise it if highlights are hard to see on a dim screen'),
          Row(
            children: [
              Text('Subtle', style: TextStyle(fontSize: 12, color: muted)),
              Expanded(
                child: Slider(
                  value: value,
                  // Ten steps keep the default (the middle) easy to find.
                  divisions: 10,
                  label: _describe(value),
                  semanticFormatterCallback: _describe,
                  onChanged: (v) => setState(() => _dragValue = v),
                  onChangeEnd: (v) {
                    widget.settings.setHighlightStrength(v);
                    setState(() => _dragValue = null);
                  },
                ),
              ),
              Text('Strong', style: TextStyle(fontSize: 12, color: muted)),
            ],
          ),
          ExcludeSemantics(
            child: Center(child: _HighlightPreview(colors: colors)),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  static String _describe(double v) {
    final percent = (v * 100).round();
    return percent == 50 ? 'Default' : '$percent%';
  }
}

/// Three rows of six cells: a selected 5 with its row, column and box
/// highlighted, and two more 5s with the same-digit highlight.
class _HighlightPreview extends StatelessWidget {
  final SudokuColors colors;

  const _HighlightPreview({required this.colors});

  static const _rows = 3;
  static const _cols = 6;
  static const (int, int) _selected = (1, 1);
  static const _values = {
    (0, 0): 3,
    (0, 4): 5,
    (1, 1): 5,
    (1, 3): 8,
    (2, 2): 1,
    (2, 5): 4,
    (2, 3): 5,
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: colors.gridThick, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < _rows; r++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var c = 0; c < _cols; c++) _cell(r, c, colorScheme),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cell(int r, int c, ColorScheme colorScheme) {
    final value = _values[(r, c)];
    final (sr, sc) = _selected;
    final selected = (r, c) == _selected;
    // Columns 0-2 are the selected cell's box.
    final related = r == sr || c == sc || c < 3;
    final same = !selected && value == _values[_selected];
    final background = selected
        ? colorScheme.primaryContainer
        : same
        ? colorScheme.primaryContainer.withValues(alpha: colors.sameDigitAlpha)
        : related
        ? colorScheme.surfaceContainerHighest.withValues(
            alpha: colors.relatedAlpha,
          )
        : colorScheme.surface;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Color.alphaBlend(background, colorScheme.surface),
        border: Border(
          left: c == 3
              ? BorderSide(color: colors.gridThick, width: 1.5)
              : BorderSide(color: colors.gridThin, width: 0.5),
          top: BorderSide(color: colors.gridThin, width: 0.5),
        ),
      ),
      alignment: Alignment.center,
      child: value == null
          ? null
          : Text(
              '$value',
              style: TextStyle(fontSize: 16, color: colorScheme.onSurface),
            ),
    );
  }
}
