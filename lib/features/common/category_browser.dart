import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/catalog/search.dart';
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

/// Categories on the side (TV, PC, tablets) or behind a picker (phones), and the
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
        _CategorySelector(entries: entries, selected: selected, onOpen: (e) => _open(context, ref, e)),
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

/// Shows the current category and opens the full list: with hundreds of
/// categories, a sideways row takes far too long to go through.
class _CategorySelector extends StatelessWidget {
  const _CategorySelector({required this.entries, required this.selected, required this.onOpen});

  final List<CategoryEntry> entries;
  final String? selected;
  final ValueChanged<CategoryEntry> onOpen;

  Future<void> _pick(BuildContext context) async {
    final picked = await showModalBottomSheet<CategoryEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CategoryPickerSheet(entries: entries, selected: selected),
    );
    if (picked != null && context.mounted) onOpen(picked);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final current = entries.where((e) => e.key == selected).firstOrNull;
    final name = current == null ? null : splitDisplayName(current.name);
    return Padding(
      padding: EdgeInsets.fromLTRB(pageGutter(context), 8, pageGutter(context), 8),
      child: Semantics(
        button: true,
        label: l.chooseCategory,
        child: Material(
          color: theme.colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _pick(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(children: [
                  Icon(current?.icon ?? Icons.category_outlined, size: 20),
                  const SizedBox(width: 12),
                  if (name?.tag != null) ...[TagBadge(name!.tag!, onImage: false), const SizedBox(width: 8)],
                  Expanded(
                    child: Text(
                      name?.title ?? l.chooseCategory,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${entries.length}', style: theme.textTheme.labelLarge),
                  const Icon(Icons.expand_more),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every category in a vertical list, narrowed by typing or by language.
/// Pops with the chosen [CategoryEntry].
class CategoryPickerSheet extends StatefulWidget {
  const CategoryPickerSheet({super.key, required this.entries, required this.selected});

  final List<CategoryEntry> entries;
  final String? selected;

  @override
  State<CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<CategoryPickerSheet> {
  static const _rowHeight = 56.0;
  static const _maxTags = 8;

  final _filter = TextEditingController();
  late final ScrollController _scroll;
  late final List<({CategoryEntry entry, DisplayName name, String search})> _rows;
  late final List<String> _tags;
  String? _tag;

  @override
  void initState() {
    super.initState();
    _rows = [
      for (final e in widget.entries) (entry: e, name: splitDisplayName(e.name), search: normalizeQuery(e.name)),
    ];
    final counts = <String, int>{};
    for (final r in _rows) {
      if (r.name.tag != null) counts.update(r.name.tag!, (n) => n + 1, ifAbsent: () => 1);
    }
    // Only the most common tags get a button; typing reaches the others.
    _tags = (counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!))).take(_maxTags).toList();
    // Opens on the current category, with a little context above it.
    final index = _rows.indexWhere((r) => r.entry.key == widget.selected);
    _scroll = ScrollController(initialScrollOffset: index > 2 ? (index - 2) * _rowHeight : 0);
  }

  @override
  void dispose() {
    _filter.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refilter(VoidCallback change) {
    setState(change);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final query = normalizeQuery(_filter.text);
    final rows = [
      for (final r in _rows)
        if ((_tag == null || r.name.tag == _tag) && r.search.contains(query)) r,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _filter,
              onChanged: (_) => _refilter(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l.filterCategories,
                suffixIcon: _filter.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l.close,
                        icon: const Icon(Icons.close),
                        onPressed: () => _refilter(_filter.clear),
                      ),
              ),
            ),
          ),
          if (_tags.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(spacing: 8, children: [
                ChoiceChip(label: Text(l.allTags), selected: _tag == null, onSelected: (_) => _refilter(() => _tag = null)),
                for (final t in _tags)
                  ChoiceChip(
                    label: Text(t),
                    selected: _tag == t,
                    onSelected: (_) => _refilter(() => _tag = _tag == t ? null : t),
                  ),
              ]),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: rows.isEmpty
                ? EmptyState(message: l.searchNoResult, icon: Icons.search_off)
                : ListView.builder(
                    controller: _scroll,
                    itemExtent: _rowHeight,
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final (:entry, :name, search: _) = rows[i];
                      final isSelected = entry.key == widget.selected;
                      return Semantics(
                        button: true,
                        selected: isSelected,
                        child: InkWell(
                          onTap: () => Navigator.pop(context, entry),
                          child: Container(
                            color: isSelected ? scheme.secondaryContainer : null,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(children: [
                              if (entry.icon != null) ...[Icon(entry.icon, size: 20), const SizedBox(width: 10)],
                              if (name.tag != null) ...[
                                TagBadge(name.tag!, onImage: false),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Text(
                                  name.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                              ),
                              if (entry.locked) Icon(Icons.lock, size: 18, semanticLabel: l.lockedCategory),
                              if (isSelected) Icon(Icons.check, color: scheme.primary),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
