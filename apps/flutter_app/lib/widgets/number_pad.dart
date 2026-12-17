import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/settings_service.dart';
import '../state/game_state.dart';
import '../theme/app_theme.dart';
import 'confirm_sheet.dart';
import 'hold_button.dart';

class NumberPad extends StatelessWidget {
  final GameState gameState;
  final BoardLayout boardLayout;
  final AssistToggles assistToggles;
  final bool animationsEnabled;

  /// Progress of a hint hold made with the keyboard (hold H), shown on the
  /// Hint button.
  final ValueListenable<double>? keyboardHoldProgress;

  /// Size of the digit keys relative to the phone layout. The side-by-side
  /// layout raises it on tablets, where phone-sized keys look lost next to
  /// a board that fills the height.
  final double scale;

  /// Whether the action row offers color mode. Off when typing in a puzzle.
  final bool showColorButton;

  const NumberPad({
    super.key,
    required this.gameState,
    required this.boardLayout,
    required this.assistToggles,
    this.animationsEnabled = false,
    this.keyboardHoldProgress,
    this.scale = 1.0,
    this.showColorButton = true,
  });

  @override
  Widget build(BuildContext context) {
    // Keyboard players use the game screen's shortcuts; keep focus (and the
    // key events that follow it) out of the pad's buttons.
    return ExcludeFocus(child: _buildPad(context));
  }

  Widget _buildPad(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Number buttons + erase in two rows.
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 400 * scale),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: gameState.isColorMode
                  ? _colorPalette(context)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Row 1: digits 1-5
                        Row(
                          children: [
                            for (var i = 1; i <= 5; i++)
                              Expanded(child: _numberButton(context, i)),
                          ],
                        ),
                        // Row 2: digits 6-9 + erase
                        Row(
                          children: [
                            for (var i = 6; i <= 9; i++)
                              Expanded(child: _numberButton(context, i)),
                            Expanded(child: _eraseButton(context)),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Action buttons.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            // Flexible + scaled-down captions keep the row inside the
            // screen at large text sizes.
            children: [
              for (final button in [
                _actionButton(
                  context,
                  icon: Icons.undo,
                  label: 'Undo',
                  onPressed:
                      gameState.isPlaying && gameState.puzzle!.history.canUndo
                      ? gameState.undo
                      : null,
                ),
                _actionButton(
                  context,
                  icon: Icons.redo,
                  label: 'Redo',
                  onPressed:
                      gameState.isPlaying && gameState.puzzle!.history.canRedo
                      ? gameState.redo
                      : null,
                ),
                if (gameState.notesEnabled) _pencilButton(context),
                if (showColorButton) _colorModeButton(context),
                if (gameState.maxHintLayer > 0) _hintButton(context),
              ])
                Flexible(child: button),
            ],
          ),
        ),
      ],
    );
  }

  Widget _numberButton(BuildContext context, int value) {
    final remaining = gameState.remainingCount(value);
    final isCompleted = remaining == 0;
    final isActive = gameState.activeNumber == value;
    final colorScheme = Theme.of(context).colorScheme;
    final isCircular = boardLayout == BoardLayout.circular;
    final showCount = assistToggles.showRemainingCount && !isCompleted;

    final duration = animationsEnabled
        ? const Duration(milliseconds: 150)
        : Duration.zero;

    final color = isCompleted
        ? colorScheme.surfaceContainerHighest
        : isActive
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerLow;

    final textColor = isCompleted
        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.5)
        : isActive
        ? colorScheme.primary
        : colorScheme.onSurface;

    // Scale the digit down rather than clip it at large text sizes.
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: '$value',
          children: [
            if (showCount)
              WidgetSpan(
                alignment: PlaceholderAlignment.top,
                child: Transform.translate(
                  offset: const Offset(1, -2),
                  child: Text(
                    '$remaining',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: textColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
          ],
        ),
        style: TextStyle(
          fontSize: 24 * scale,
          fontWeight: FontWeight.w400,
          color: textColor,
        ),
      ),
    );

    final Widget button = isCircular
        ? AspectRatio(
            aspectRatio: 1.0,
            child: Material(
              color: color,
              shape: const CircleBorder(),
              child: InkWell(
                canRequestFocus: false,
                customBorder: const CircleBorder(),
                onTap: isCompleted ? null : () => gameState.enterValue(value),
                child: Center(child: label),
              ),
            ),
          )
        : Material(
            color: color,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(8),
              onTap: isCompleted ? null : () => gameState.enterValue(value),
              child: SizedBox(
                height: 48 * scale,
                child: Center(child: label),
              ),
            ),
          );

    return Semantics(
      container: true,
      button: true,
      enabled: !isCompleted,
      selected: isActive,
      label: '$value',
      value: isCompleted ? 'all placed' : '$remaining left',
      onTap: isCompleted ? null : () => gameState.enterValue(value),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedScale(
          scale: isActive ? 1.08 : 1.0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: isCompleted ? 0.5 : 1.0,
            duration: duration,
            child: button,
          ),
        ),
      ),
    );
  }

  /// Color mode's replacement for the digit keys, in the same two rows of
  /// five: colors 1-4 and Remove, colors 5-8 and Clear all. Keys 1-8 pick
  /// the same colors from a keyboard.
  Widget _colorPalette(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var i = 1; i <= 4; i++)
              Expanded(child: _colorSwatch(context, i)),
            Expanded(
              child: _paletteAction(
                context,
                icon: Icons.format_color_reset_outlined,
                label: 'Remove color',
                selected: gameState.activeColor == 0,
                onTap: () => gameState.chooseColor(0),
              ),
            ),
          ],
        ),
        Row(
          children: [
            for (var i = 5; i <= 8; i++)
              Expanded(child: _colorSwatch(context, i)),
            Expanded(
              child: _paletteAction(
                context,
                icon: Icons.layers_clear_outlined,
                label: 'Clear all colors',
                selected: false,
                onTap: gameState.puzzle?.hasColors ?? false
                    ? gameState.clearAllColors
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _colorSwatch(BuildContext context, int color) {
    final colorScheme = Theme.of(context).colorScheme;
    final marks = Theme.of(context).extension<SudokuColors>()!.colorMarks;
    final isActive = gameState.activeColor == color;
    final isCircular = boardLayout == BoardLayout.circular;
    final duration = animationsEnabled
        ? const Duration(milliseconds: 150)
        : Duration.zero;
    final border = BorderSide(
      color: isActive ? colorScheme.primary : colorScheme.outlineVariant,
      width: isActive ? 3 : 1,
    );
    final shape = isCircular
        ? CircleBorder(side: border)
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: border,
          );

    final Widget swatch = Material(
      color: marks[color - 1],
      shape: shape,
      child: InkWell(
        canRequestFocus: false,
        customBorder: shape,
        onTap: () => gameState.chooseColor(color),
        child: isCircular
            ? const SizedBox.expand()
            : SizedBox(height: 48 * scale),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      selected: isActive,
      label: SudokuColors.colorMarkNames[color - 1],
      onTap: () => gameState.chooseColor(color),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedScale(
          scale: isActive ? 1.08 : 1.0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: isCircular
              ? AspectRatio(aspectRatio: 1.0, child: swatch)
              : swatch,
        ),
      ),
    );
  }

  /// Remove and Clear all, styled like the erase key.
  Widget _paletteAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCircular = boardLayout == BoardLayout.circular;
    final color = selected
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerLow;
    final iconWidget = Icon(
      icon,
      size: 22 * scale,
      color: onTap == null
          ? colorScheme.onSurfaceVariant.withValues(alpha: 0.4)
          : selected
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant,
    );
    final shape = isCircular
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    final Widget button = Material(
      color: color,
      shape: shape,
      child: InkWell(
        canRequestFocus: false,
        customBorder: shape,
        onTap: onTap,
        child: isCircular
            ? Center(child: iconWidget)
            : SizedBox(
                height: 48 * scale,
                child: Center(child: iconWidget),
              ),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: isCircular
              ? AspectRatio(aspectRatio: 1.0, child: button)
              : button,
        ),
      ),
    );
  }

  Widget _eraseButton(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCircular = boardLayout == BoardLayout.circular;
    final isActive = gameState.isEraseMode;

    final duration = animationsEnabled
        ? const Duration(milliseconds: 150)
        : Duration.zero;

    final color = isActive
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerLow;
    final iconColor = isActive
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;

    final icon = Icon(
      Icons.backspace_outlined,
      size: 22 * scale,
      color: iconColor,
    );

    final Widget button = isCircular
        ? AspectRatio(
            aspectRatio: 1.0,
            child: Material(
              color: color,
              shape: const CircleBorder(),
              child: InkWell(
                canRequestFocus: false,
                customBorder: const CircleBorder(),
                onTap: gameState.clearCell,
                child: Center(child: icon),
              ),
            ),
          )
        : Material(
            color: color,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(8),
              onTap: gameState.clearCell,
              child: SizedBox(
                height: 48 * scale,
                child: Center(child: icon),
              ),
            ),
          );

    return Semantics(
      container: true,
      button: true,
      selected: isActive,
      label: 'Erase',
      onTap: gameState.clearCell,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedScale(
          scale: isActive ? 1.08 : 1.0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: button,
        ),
      ),
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    VoidCallback? onPressed,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    // Merge so a screen reader announces one "Undo" button, not an unnamed
    // button followed by a stray caption.
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.outlined(
            icon: Icon(icon),
            onPressed: onPressed,
            color: colorScheme.onSurfaceVariant,
            disabledColor: colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 2),
          _caption(label, colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }

  /// Caption under an action button, scaled down rather than overflowing
  /// at large text sizes.
  static Widget _caption(String text, Color color) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(fontSize: 11, color: color),
    ),
  );

  Widget _pencilButton(BuildContext context) {
    final isActive = gameState.isPencilMode;
    final colorScheme = Theme.of(context).colorScheme;
    final duration = animationsEnabled
        ? const Duration(milliseconds: 150)
        : Duration.zero;

    return MergeSemantics(
      child: Semantics(
        toggled: isActive,
        onLongPressHint: assistToggles.autoFillNotes ? 'fill all notes' : null,
        child: GestureDetector(
          onLongPress: assistToggles.autoFillNotes
              ? () => _showAutoFillDialog(context)
              : null,
          child: AnimatedScale(
            scale: isActive ? 1.08 : 1.0,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton.outlined(
                  icon: Icon(
                    Icons.edit_outlined,
                    color: isActive
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  onPressed: gameState.togglePencilMode,
                  style: isActive
                      ? IconButton.styleFrom(
                          backgroundColor: colorScheme.primaryContainer,
                        )
                      : null,
                ),
                const SizedBox(height: 2),
                _caption(
                  'Notes',
                  isActive ? colorScheme.primary : colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _colorModeButton(BuildContext context) {
    final isActive = gameState.isColorMode;
    final colorScheme = Theme.of(context).colorScheme;
    final duration = animationsEnabled
        ? const Duration(milliseconds: 150)
        : Duration.zero;
    final color = isActive ? colorScheme.primary : colorScheme.onSurfaceVariant;

    return MergeSemantics(
      child: Semantics(
        toggled: isActive,
        child: AnimatedScale(
          scale: isActive ? 1.08 : 1.0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.outlined(
                icon: Icon(Icons.palette_outlined, color: color),
                onPressed: gameState.isPlaying
                    ? gameState.toggleColorMode
                    : null,
                style: isActive
                    ? IconButton.styleFrom(
                        backgroundColor: colorScheme.primaryContainer,
                      )
                    : null,
              ),
              const SizedBox(height: 2),
              _caption('Color', color),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAutoFillDialog(BuildContext context) async {
    final confirmed = await gameState.whileClockHeld(
      () => showConfirmSheet(
        context: context,
        icon: Icons.note_add_outlined,
        title: 'Fill all candidate notes?',
        message:
            'This will compute and fill valid candidates for '
            'every empty cell.',
        confirmLabel: 'Fill',
      ),
    );
    if (confirmed) gameState.autoFillAllNotes();
  }

  Widget _hintBadge(BuildContext context) {
    final totalHints = gameState.totalHints;
    if (totalHints == 0) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    return Positioned(
      top: -2,
      right: -2,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          constraints: const BoxConstraints(minWidth: 16),
          decoration: BoxDecoration(
            color: colorScheme.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$totalHints',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: colorScheme.onPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  /// Spoken name of the hint button, including how many hints were used.
  String get _hintSemanticLabel {
    final used = gameState.totalHints;
    return used == 0 ? 'Hint' : 'Hint, $used used';
  }

  Widget _hintActionWithBadge(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: true,
      enabled: false,
      label: _hintSemanticLabel,
      hint: 'Use More in the hint panel',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton.outlined(
                icon: const Icon(Icons.lightbulb_outline),
                onPressed: null,
                color: colorScheme.onSurfaceVariant,
                disabledColor: colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.3,
                ),
              ),
              _hintBadge(context),
            ],
          ),
          const SizedBox(height: 2),
          _caption('Hint', colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }

  Widget _hintButton(BuildContext context) {
    // Disable the hold button while a hint is showing at a non-max layer
    // (advancing is done through "More" in the hint panel).
    final canRequestNew =
        gameState.currentHint == null ||
        gameState.hintLayer >= gameState.maxHintLayer;

    if (!canRequestNew) {
      return _hintActionWithBadge(context);
    }

    final colorScheme = Theme.of(context).colorScheme;
    final color = colorScheme.onSurfaceVariant;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HoldButton(
          holdDuration: const Duration(milliseconds: 1500),
          onActivated: gameState.requestHint,
          enabled: !gameState.isHintLoading,
          semanticLabel: _hintSemanticLabel,
          externalProgress: keyboardHoldProgress,
          builder: (context, progress) {
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                AbsorbPointer(
                  child: IconButton.outlined(
                    icon: const Icon(Icons.lightbulb_outline),
                    onPressed: () {},
                    color: color,
                  ),
                ),
                if (gameState.isHintLoading)
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: colorScheme.primary,
                    ),
                  )
                else if (progress > 0)
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 2.5,
                      color: colorScheme.primary,
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                _hintBadge(context),
              ],
            );
          },
        ),
        const SizedBox(height: 2),
        ExcludeSemantics(child: _caption('Hint', color)),
      ],
    );
  }
}
