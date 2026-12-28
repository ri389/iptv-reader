import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import '../parental/pin_dialogs.dart';

class CategoryEntry {
  const CategoryEntry(this.key, this.name, {this.locked = false, this.icon});

  final String key;
  final String name;
  final bool locked;
  final IconData? icon;
}

/// First entry that can be shown without the PIN.
String? defaultCategory(List<CategoryEntry> entries, String? current) {
  final match = entries.where((e) => e.key == current && !e.locked).firstOrNull;
  if (match != null) return match.key;
  return entries.where((e) => !e.locked).firstOrNull?.key;
}

/// Categories on the side (TV, PC, tablets) or as chips (phones), and the
/// content of the selected one. Locked categories ask for the PIN (PAR-01).
class CategoryBrowser extends ConsumerWidget {
  const CategoryBrowser({
    super.key,
    required this.entries,
    required this.selected,
    required this.onSelect,
    required this.child,
    this.sideWidth = 270,
  });

  final List<CategoryEntry> entries;
  final String? selected;
  final ValueChanged<String> onSelect;
  final Widget child;
  final double sideWidth;

  Future<void> _open(BuildContext context, WidgetRef ref, CategoryEntry e) async {
    if (e.locked && !await requirePin(context, ref)) return;
    onSelect(e.key);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    if (!wide) {
      return Column(children: [
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final e = entries[i];
              return ChoiceChip(
                avatar: e.locked ? const Icon(Icons.lock, size: 16) : (e.icon == null ? null : Icon(e.icon, size: 16)),
                label: Text(e.name),
                selected: e.key == selected,
                onSelected: (_) => _open(context, ref, e),
              );
            },
          ),
        ),
        Expanded(child: child),
      ]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: sideWidth,
          child: FocusTraversalGroup(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: entries.length,
              itemBuilder: (_, i) {
                final e = entries[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  child: FocusCard(
                    scale: 1.02,
                    autofocus: e.key == selected,
                    // Moving the focus is enough to browse (remote-first),
                    // except into a locked category.
                    onFocus: e.locked ? null : () => onSelect(e.key),
                    onPressed: () => _open(context, ref, e),
                    semanticLabel: e.locked ? '${e.name}, ${l.lockedCategory}' : e.name,
                    child: Container(
                      color: e.key == selected ? Theme.of(context).colorScheme.secondaryContainer : null,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(children: [
                        if (e.icon != null) ...[Icon(e.icon, size: 18), const SizedBox(width: 8)],
                        Expanded(child: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        if (e.locked) const Icon(Icons.lock, size: 18),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: FocusTraversalGroup(child: child)),
      ],
    );
  }
}
