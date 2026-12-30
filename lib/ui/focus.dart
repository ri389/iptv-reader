import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Focus rings are for the remote, the keyboard and the mouse; on touch
/// screens they would only look like a stray selection (ERG-01).
bool get showFocusRing => FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

bool isSelectKey(LogicalKeyboardKey k) =>
    k == LogicalKeyboardKey.select ||
    k == LogicalKeyboardKey.enter ||
    k == LogicalKeyboardKey.numpadEnter ||
    k == LogicalKeyboardKey.gameButtonA;

/// Detects a short and a long press of OK on a remote or keyboard
/// (FAV-01: long press on OK opens favorites and options).
class SelectKeyHandler {
  SelectKeyHandler({required this.onPress, this.onLongPress});

  VoidCallback onPress;
  VoidCallback? onLongPress;
  Timer? _timer;
  bool _down = false;
  bool _longFired = false;

  static const longPressDelay = Duration(milliseconds: 550);

  KeyEventResult handle(KeyEvent event) {
    if (!isSelectKey(event.logicalKey)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _down = true;
      _longFired = false;
      _timer?.cancel();
      if (onLongPress != null) {
        _timer = Timer(longPressDelay, () {
          if (_down) {
            _longFired = true;
            onLongPress!();
          }
        });
      }
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is KeyUpEvent) {
      _timer?.cancel();
      final wasDown = _down;
      _down = false;
      if (wasDown && !_longFired) onPress();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void dispose() => _timer?.cancel();
}

/// Blue tint, outline and soft glow of the current entry in menus and lists.
BoxDecoration? selectedDecoration(ColorScheme scheme, bool selected, double radius) => !selected
    ? null
    : BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: accent, width: 1.5),
      );

/// The building block of every list and grid: grows and glows when focused
/// (ERG-01), opens on OK, click or tap, offers options on long press,
/// right click or long touch.
class FocusCard extends StatefulWidget {
  const FocusCard({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPress,
    this.onFocus,
    this.autofocus = false,
    this.focusNode,
    this.borderRadius = 12,
    this.scale = 1.06,
    this.semanticLabel,
    this.selected,
  });

  final Widget child;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final VoidCallback? onFocus;
  final bool autofocus;
  final FocusNode? focusNode;
  final double borderRadius;
  final double scale;
  final String? semanticLabel;

  /// Current entry of a menu or a list, for screen readers (ERG-08).
  final bool? selected;

  @override
  State<FocusCard> createState() => _FocusCardState();
}

class _FocusCardState extends State<FocusCard> {
  late final _keys = SelectKeyHandler(onPress: widget.onPressed, onLongPress: widget.onLongPress);
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  void _onHighlightMode(FocusHighlightMode _) {
    if (mounted && _focused) setState(() {});
  }

  @override
  void didUpdateWidget(FocusCard old) {
    super.didUpdateWidget(old);
    _keys
      ..onPress = widget.onPressed
      ..onLongPress = widget.onLongPress;
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    _keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false; // ERG-07
    final focused = _focused && showFocusRing;
    final active = focused || _hovered;
    final radius = BorderRadius.circular(widget.borderRadius);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (f) {
            widget.onFocus?.call();
            Scrollable.ensureVisible(
              context,
              alignment: 0.5,
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
            );
          }
        },
        onKeyEvent: (_, e) => _keys.handle(e),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onPressed,
            onLongPress: widget.onLongPress,
            onSecondaryTap: widget.onLongPress,
            child: AnimatedScale(
              scale: focused ? widget.scale : 1,
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 140),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: focused ? accent : (active ? accent.withValues(alpha: 0.35) : Colors.transparent),
                    width: 2,
                  ),
                  boxShadow: focused
                      ? [BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 18, spreadRadius: 1)]
                      : const [],
                ),
                child: ClipRRect(borderRadius: radius, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button that works the same with the remote, the mouse and touch.
class TvButton extends StatelessWidget {
  const TvButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.autofocus = false,
    this.primary = false,
    this.focusNode,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool autofocus;
  final bool primary;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)), // ERG-02
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
      side: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.focused) && showFocusRing ? const BorderSide(color: accent, width: 3) : null,
      ),
    );
    final child = icon == null
        ? Text(label)
        : Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon), const SizedBox(width: 8), Text(label)]);
    return primary
        ? FilledButton(
            onPressed: onPressed, autofocus: autofocus, focusNode: focusNode, style: style, child: child)
        : OutlinedButton(
            onPressed: onPressed, autofocus: autofocus, focusNode: focusNode, style: style, child: child);
  }
}
