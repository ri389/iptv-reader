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
    this.title,
    this.sideWidth = 270,
  });

  final List<CategoryEntry> entries;
  final String? selected;
  final ValueChanged<String> onSelect;
  final Widget child;
  final String? title;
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
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null) ScreenHeader(title!),
        _ChipBar(entries: entries, selected: selected, onOpen: (e) => _open(context, ref, e)),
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
              itemCount: entries.length + (title == null ? 0 : 1),
              itemBuilder: (_, index) {
                if (title != null && index == 0) return ScreenHeader(title!);
                final e = entries[index - (title == null ? 0 : 1)];
                final name = splitDisplayName(e.name);
                final isSelected = e.key == selected;
                final scheme = Theme.of(context).colorScheme;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  child: FocusCard(
                    scale: 1.02,
                    autofocus: isSelected,
                    // Moving the focus is enough to browse (remote-first),
                    // except into a locked category.
                    onFocus: e.locked ? null : () => onSelect(e.key),
                    onPressed: () => _open(context, ref, e),
                    semanticLabel: e.locked ? '${name.title}, ${l.lockedCategory}' : name.title,
                    child: Container(
                      color: isSelected ? scheme.secondaryContainer : null,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(children: [
                        if (e.icon != null) ...[Icon(e.icon, size: 18), const SizedBox(width: 8)],
                        if (name.tag != null) ...[TagBadge(name.tag!, onImage: false), const SizedBox(width: 8)],
                        Expanded(
                          child: Text(
                            name.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: isSelected ? FontWeight.w700 : null),
                          ),
                        ),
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

/// Horizontal category chips; the selected one is always brought into view.
class _ChipBar extends StatefulWidget {
  const _ChipBar({required this.entries, required this.selected, required this.onOpen});

  final List<CategoryEntry> entries;
  final String? selected;
  final ValueChanged<CategoryEntry> onOpen;

  @override
  State<_ChipBar> createState() => _ChipBarState();
}

class _ChipBarState extends State<_ChipBar> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(_ChipBar old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal(animate: true);
  }

  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _selectedKey.currentContext;
      if (ctx == null || !mounted) return;
      final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.3,
        duration: animate && !reduceMotion ? const Duration(milliseconds: 250) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final gutter = pageGutter(context);
    final scheme = Theme.of(context).colorScheme;
    // A Row in a scroll view (not a lazy list) so the selected chip exists
    // and can be scrolled to; categories number in the dozens at most.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
      child: Row(children: [
        for (final e in widget.entries)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Builder(builder: (context) {
              final name = splitDisplayName(e.name);
              final selected = e.key == widget.selected;
              return ChoiceChip(
                key: selected ? _selectedKey : null,
                avatar: e.locked ? const Icon(Icons.lock, size: 16) : (e.icon == null ? null : Icon(e.icon, size: 16)),
                label: Text.rich(TextSpan(children: [
                  if (name.tag != null)
                    TextSpan(
                      text: '${name.tag}  ',
                      style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant, fontSize: 12),
                    ),
                  TextSpan(text: name.title),
                ])),
                selected: selected,
                onSelected: (_) => widget.onOpen(e),
              );
            }),
          ),
      ]),
    );
  }
}
