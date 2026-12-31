import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import 'widgets.dart';

/// Turns the pointer of the TV on and off, for remotes without a Menu key.
class TvPointerButton extends ConsumerWidget {
  const TvPointerButton({super.key, this.labelled = false});

  final bool labelled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final on = ref.watch(tvPointerProvider).value ?? false;
    void toggle() => setTvPointer(ref, !on);
    if (labelled) {
      return TextButton.icon(
        onPressed: toggle,
        icon: Icon(on ? Icons.mouse : Icons.mouse_outlined),
        label: Text(on ? l.tvPointerStop : l.tvPointerStart),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      );
    }
    return IconButton(
      tooltip: l.tvPointer,
      isSelected: on,
      icon: const Icon(Icons.mouse_outlined),
      selectedIcon: const Icon(Icons.mouse),
      onPressed: toggle,
    );
  }
}
