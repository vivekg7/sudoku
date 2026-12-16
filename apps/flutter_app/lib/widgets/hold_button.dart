import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A widget that requires a sustained press to activate.
///
/// The [builder] receives the current hold progress (0.0-1.0) so callers
/// can render custom visual feedback (progress ring, bar, opacity, etc.).
///
/// Screen reader users cannot hold a pointer down, so the button also
/// exposes a long-press accessibility action. It keeps the same friction:
/// invoking it starts the hold, which completes on its own after
/// [holdDuration] unless the button goes away first.
class HoldButton extends StatefulWidget {
  /// How long the user must hold to activate.
  final Duration holdDuration;

  /// Called when the hold completes successfully.
  final VoidCallback onActivated;

  /// Whether the button accepts input.
  final bool enabled;

  /// Spoken name of the button, e.g. "Hint".
  final String semanticLabel;

  /// Hold progress driven from elsewhere, e.g. a held keyboard key. The
  /// builder shows whichever of this and the pointer hold is further along.
  final ValueListenable<double>? externalProgress;

  /// Builds the widget given the current hold [progress] (0.0-1.0).
  final Widget Function(BuildContext context, double progress) builder;

  const HoldButton({
    super.key,
    this.holdDuration = const Duration(milliseconds: 1500),
    required this.onActivated,
    required this.builder,
    required this.semanticLabel,
    this.enabled = true,
    this.externalProgress,
  });

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        HapticFeedback.mediumImpact();
        widget.onActivated();
        _controller.reset();
      }
    });
  }

  @override
  void didUpdateWidget(HoldButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.holdDuration != oldWidget.holdDuration) {
      _controller.duration = widget.holdDuration;
    }
    if (!widget.enabled) _cancel();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.holdDuration.inMilliseconds / 1000;
    final external = widget.externalProgress;
    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled,
      label: widget.semanticLabel,
      hint: 'Hold for ${_formatSeconds(seconds)} seconds',
      onLongPressHint: 'reveal',
      onLongPress: widget.enabled ? _startAssistedHold : null,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: widget.enabled ? (_) => _controller.forward() : null,
        onPointerUp: (_) => _cancel(),
        onPointerCancel: (_) => _cancel(),
        child: AnimatedBuilder(
          animation: Listenable.merge([_controller, ?external]),
          builder: (context, _) {
            final progress = external == null
                ? _controller.value
                : (external.value > _controller.value
                      ? external.value
                      : _controller.value);
            return widget.builder(context, progress);
          },
        ),
      ),
    );
  }

  /// Starts a hold that completes by itself, for the accessibility action.
  void _startAssistedHold() {
    if (!_controller.isAnimating) _controller.forward(from: 0);
  }

  void _cancel() {
    if (_controller.isAnimating) _controller.reset();
  }

  static String _formatSeconds(double s) =>
      s == s.roundToDouble() ? '${s.round()}' : s.toStringAsFixed(1);
}
