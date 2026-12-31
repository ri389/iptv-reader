import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/parental/pin_service.dart';
import '../../ui/remote_field.dart';
import '../../ui/widgets.dart';

final pinServiceProvider = Provider<PinService>(
  (ref) => PinService(ref.watch(databaseProvider), ref.watch(credentialsStoreProvider)),
);

final hasPinProvider = StreamProvider<bool>((ref) => ref.watch(pinServiceProvider).watchHasPin());

/// Asks for the PIN when one is set and content is still locked.
/// Returns true when the user may continue (PAR-01).
Future<bool> requirePin(BuildContext context, WidgetRef ref) async {
  if (ref.read(parentalUnlockedProvider)) return true;
  if (!await ref.read(pinServiceProvider).hasPin()) return true;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(context: context, builder: (_) => const _CheckPinDialog()) ?? false;
  if (ok) ref.read(parentalUnlockedProvider.notifier).unlock();
  return ok;
}

/// Asks twice for a new 4-digit PIN and saves it.
Future<bool> setNewPin(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final first = await showDialog<String>(context: context, builder: (_) => _PinPadDialog(title: l.newPin));
  if (first == null || !context.mounted) return false;
  final second = await showDialog<String>(context: context, builder: (_) => _PinPadDialog(title: l.confirmPin));
  if (second == null || !context.mounted) return false;
  if (first != second) {
    showMessage(context, l.pinMismatch);
    return false;
  }
  await ref.read(pinServiceProvider).setPin(first);
  if (context.mounted) showMessage(context, l.pinSaved);
  return true;
}

/// A 4-digit pad that works with the remote's arrows and OK, the number
/// keys of a remote or keyboard, and touch.
class _PinPad extends StatefulWidget {
  const _PinPad({required this.onComplete, this.error});

  final ValueChanged<String> onComplete;
  final String? error;

  @override
  State<_PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<_PinPad> {
  String _digits = '';

  void _add(int d) {
    if (_digits.length >= 4) return;
    setState(() => _digits += '$d');
    if (_digits.length == 4) {
      final code = _digits;
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        setState(() => _digits = '');
        widget.onComplete(code);
      });
    }
  }

  void _erase() {
    if (_digits.isNotEmpty) setState(() => _digits = _digits.substring(0, _digits.length - 1));
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final label = e.logicalKey.keyLabel;
    final digit = int.tryParse(label.replaceAll('Numpad ', ''));
    if (digit != null && digit >= 0 && digit <= 9) {
      _add(digit);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _erase();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    Widget key(int d, {bool autofocus = false}) => SizedBox(
          width: 72,
          height: 56,
          child: OutlinedButton(
            autofocus: autofocus,
            onPressed: () => _add(d),
            child: Semantics(label: l.digitKey(d), child: Text('$d', style: const TextStyle(fontSize: 22))),
          ),
        );
    return Focus(
      onKeyEvent: _onKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  margin: const EdgeInsets.all(8),
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _digits.length ? scheme.primary : Colors.transparent,
                    border: Border.all(color: scheme.primary, width: 2),
                  ),
                ),
            ],
          ),
          if (widget.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(widget.error!, textAlign: TextAlign.center, style: TextStyle(color: scheme.error)),
              ),
            ),
          const SizedBox(height: 16),
          FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final row in const [
                  [1, 2, 3],
                  [4, 5, 6],
                  [7, 8, 9],
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final d in row)
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: key(d, autofocus: d == 5)),
                      ],
                    ),
                  ),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(width: 80),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: key(0)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: SizedBox(
                      width: 72,
                      height: 56,
                      child: IconButton(tooltip: l.eraseKey, onPressed: _erase, icon: const Icon(Icons.backspace_outlined)),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PinPadDialog extends StatelessWidget {
  const _PinPadDialog({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(title, textAlign: TextAlign.center),
        content: _PinPad(onComplete: (code) => Navigator.pop(context, code)),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.cancel))],
      );
}

class _CheckPinDialog extends ConsumerStatefulWidget {
  const _CheckPinDialog();

  @override
  ConsumerState<_CheckPinDialog> createState() => _CheckPinDialogState();
}

class _CheckPinDialogState extends ConsumerState<_CheckPinDialog> {
  String? _error;

  Future<void> _check(String code) async {
    final l = context.l10n;
    final r = await ref.read(pinServiceProvider).verify(code);
    if (!mounted) return;
    switch (r.check) {
      case PinCheck.ok:
        Navigator.pop(context, true);
      case PinCheck.wrong:
        setState(() => _error = l.pinWrong(r.attemptsLeft));
      case PinCheck.blocked:
        setState(() => _error = l.pinBlocked((r.blockedFor.inSeconds / 60).ceil()));
    }
  }

  Future<void> _forgot() async {
    final l = context.l10n;
    final controller = TextEditingController();
    final secret = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.forgotPin),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l.forgotPinHelp),
          const SizedBox(height: 12),
          RemoteField(
            autofocus: true,
            builder: (node, autofocus) => TextField(
              focusNode: node,
              controller: controller,
              autofocus: autofocus,
              obscureText: true,
              onSubmitted: (v) => Navigator.pop(c, v),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(c, controller.text), child: Text(l.resetPin)),
        ],
      ),
    );
    controller.dispose();
    if (secret == null || !mounted) return;
    if (await ref.read(pinServiceProvider).resetWithAccountSecret(secret)) {
      if (!mounted) return;
      showMessage(context, l.pinRemoved);
      Navigator.pop(context, true);
    } else if (mounted) {
      setState(() => _error = l.resetFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.enterPin, textAlign: TextAlign.center),
      content: _PinPad(onComplete: _check, error: _error),
      actions: [
        TextButton(onPressed: _forgot, child: Text(l.forgotPin)),
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
      ],
    );
  }
}
