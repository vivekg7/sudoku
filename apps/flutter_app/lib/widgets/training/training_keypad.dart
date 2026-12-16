import 'package:material_ui/material_ui.dart';

/// One key on a [TrainingKeypad].
class TrainingKey {
  final int? digit;
  final IconData? icon;

  /// Read by screen readers and shown as a tooltip; required for icon keys.
  final String? label;

  final VoidCallback? onTap;

  /// Highlighted as the currently armed digit.
  final bool active;

  /// Drawn in the primary colour (submit-style keys).
  final bool primary;

  /// A digit key.
  const TrainingKey.digit(this.digit, {this.onTap, this.active = false})
    : icon = null,
      label = null,
      primary = false;

  /// An action key, e.g. submit or delete.
  const TrainingKey.icon(
    IconData this.icon, {
    required String this.label,
    this.onTap,
    this.primary = false,
  }) : digit = null,
       active = false;

  bool get enabled => onTap != null;
}

/// The digit pad shared by the training games.
///
/// Rows are laid out on a grid [columns] keys wide. With [fillRows] each row
/// shares the full width; without it, keys keep one column's width and short
/// rows are centred (Number Rush's 5 + 4 layout).
class TrainingKeypad extends StatelessWidget {
  final List<List<TrainingKey>> rows;
  final int columns;
  final bool fillRows;

  /// Round keys, following the "circular" board layout setting.
  final bool circular;

  const TrainingKeypad({
    super.key,
    required this.rows,
    this.columns = 5,
    this.fillRows = true,
    this.circular = false,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [for (final row in rows) _buildRow(row)],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(List<TrainingKey> keys) {
    Widget cell(TrainingKey key, {int flex = 1}) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: _TrainingKeyButton(trainingKey: key, circular: circular),
      ),
    );

    if (fillRows || keys.length >= columns) {
      return Row(children: [for (final key in keys) cell(key)]);
    }
    // Keep each key one column wide: work in half-columns so an odd gap
    // splits evenly on both sides.
    final gap = columns - keys.length;
    return Row(
      children: [
        Spacer(flex: gap),
        for (final key in keys) cell(key, flex: 2),
        Spacer(flex: gap),
      ],
    );
  }
}

class _TrainingKeyButton extends StatelessWidget {
  final TrainingKey trainingKey;
  final bool circular;

  const _TrainingKeyButton({required this.trainingKey, required this.circular});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final key = trainingKey;
    final enabled = key.enabled;

    final Color background;
    final Color foreground;
    if (key.primary) {
      background = enabled
          ? colorScheme.primary
          : colorScheme.primary.withValues(alpha: 0.3);
      foreground = enabled
          ? colorScheme.onPrimary
          : colorScheme.onPrimary.withValues(alpha: 0.5);
    } else if (key.active) {
      background = colorScheme.primaryContainer;
      foreground = colorScheme.primary;
    } else {
      background = enabled
          ? colorScheme.surfaceContainerHigh
          : colorScheme.surfaceContainerHigh.withValues(alpha: 0.5);
      foreground = enabled
          ? colorScheme.onSurface
          : colorScheme.onSurface.withValues(alpha: 0.3);
    }

    final Widget face = key.digit != null
        ? Text(
            '${key.digit}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          )
        : Icon(key.icon, color: foreground, size: 24);

    final ShapeBorder shape = circular
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

    Widget button = Material(
      color: background,
      shape: shape,
      child: InkWell(
        // Keys are typed on a keyboard directly; keeping them out of focus
        // traversal stops Enter from re-pressing the last tapped key.
        canRequestFocus: false,
        customBorder: shape,
        onTap: key.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(child: FittedBox(child: face)),
        ),
      ),
    );
    if (circular) button = AspectRatio(aspectRatio: 1, child: button);

    button = Semantics(
      button: true,
      enabled: enabled,
      selected: key.active,
      label: key.digit != null ? 'Digit ${key.digit}' : key.label,
      excludeSemantics: true,
      onTap: key.onTap,
      child: button,
    );
    if (key.label != null) {
      button = Tooltip(message: key.label!, child: button);
    }
    return button;
  }
}
