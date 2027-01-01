import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import 'focus.dart';
import 'theme.dart';

/// A text field for the remote (ERG-01): on a TV, the arrows only pass over
/// it, and OK opens the keyboard. Elsewhere it is the plain field.
class RemoteField extends ConsumerStatefulWidget {
  const RemoteField({super.key, required this.builder, this.focusNode, this.autofocus = false});

  /// Builds the field, which must use this node and this autofocus.
  final Widget Function(FocusNode node, bool autofocus) builder;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  ConsumerState<RemoteField> createState() => _RemoteFieldState();
}

class _RemoteFieldState extends ConsumerState<RemoteField> {
  final _outer = FocusNode(debugLabel: 'field for the remote');
  FocusNode? _own;
  FocusNode? _listened;
  late final bool _tv = ref.read(isTvProvider);
  bool _ring = false;
  bool _typing = false;

  FocusNode get _inner => widget.focusNode ?? (_own ??= FocusNode(debugLabel: 'text'));

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(RemoteField old) {
    super.didUpdateWidget(old);
    _listen();
  }

  void _listen() {
    if (!_tv || _listened == _inner) return;
    _listened?.removeListener(_onInner);
    _listened = _inner
      ..skipTraversal = true
      ..addListener(_onInner);
  }

  /// Once the text is confirmed, nothing would be selected any more.
  void _onInner() {
    final typing = _inner.hasFocus;
    if (_typing && !typing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final now = FocusManager.instance.primaryFocus;
        if (now == null || (now is FocusScopeNode && now == _outer.enclosingScope)) _outer.requestFocus();
      });
    }
    _typing = typing;
  }

  @override
  void dispose() {
    _listened?.removeListener(_onInner);
    _outer.dispose();
    _own?.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (_inner.hasPrimaryFocus) {
      // The keyboard was closed with Back: the arrows leave the field.
      final direction = switch (k) {
        LogicalKeyboardKey.arrowUp => TraversalDirection.up,
        LogicalKeyboardKey.arrowDown => TraversalDirection.down,
        _ => null,
      };
      if (direction != null) {
        _outer.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _outer.focusInDirection(direction);
        });
        WidgetsBinding.instance.scheduleFrame();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.gameButtonA) {
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!_outer.hasPrimaryFocus) return KeyEventResult.ignored;
    if (isSelectKey(k)) {
      if (e is KeyDownEvent) _inner.requestFocus();
      return KeyEventResult.handled;
    }
    // Buttons inside the field, such as the one that shows the password.
    if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowLeft) {
      final right = k == LogicalKeyboardKey.arrowRight;
      final middle = _outer.rect.center.dx;
      final inside = [
        for (final n in _outer.traversalDescendants)
          if (right ? n.rect.center.dx > middle : n.rect.center.dx < middle) n,
      ]..sort((a, b) => a.rect.left.compareTo(b.rect.left));
      if (inside.isNotEmpty) {
        (right ? inside.first : inside.last).requestFocus();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (!_tv) return widget.builder(_inner, widget.autofocus);
    return Focus(
      focusNode: _outer,
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      onFocusChange: (_) => _update(),
      child: ListenableBuilder(
        listenable: _outer,
        builder: (_, child) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: _outer.hasPrimaryFocus && showFocusRing ? accent : Colors.transparent, width: 3),
          ),
          child: child,
        ),
        // A click of the pointer elsewhere ends the typing: otherwise the
        // keyboard opens again on coming back from a channel.
        child: TapRegion(
          onTapOutside: (_) {
            if (_inner.hasFocus) _inner.unfocus();
          },
          child: widget.builder(_inner, false),
        ),
      ),
    );
  }

  void _update() {
    final ring = _outer.hasPrimaryFocus;
    if (ring == _ring) return;
    _ring = ring;
    if (ring) {
      Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 180));
    }
  }
}
