import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/catalog/search.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/remote_field.dart';
import '../../ui/widgets.dart';
import '../parental/pin_dialogs.dart';

class CategoryEntry {
  const CategoryEntry(this.key, this.name, {this.locked = false, this.icon, this.count});

  final String key;
  final String name;
  final bool locked;
  final IconData? icon;

  /// Number of channels, films or series inside.
  final int? count;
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
    this.sideTitle,
    this.panelKey,
  });

  final List<CategoryEntry> entries;
  final String? selected;
  final ValueChanged<String> onSelect;
  final Widget child;

  /// Above the side list on wide screens.
  final String? sideTitle;

  /// Navigator of the content panel, where detail pages open.
  final GlobalKey<NavigatorState>? panelKey;

  Future<void> _open(BuildContext context, WidgetRef ref, CategoryEntry e) async {
    if (e.locked && !await requirePin(context, ref)) return;
    panelKey?.currentState?.popUntil((r) => r.isFirst);
    onSelect(e.key);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isWide(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _CategorySelector(entries: entries, selected: selected, onOpen: (e) => _open(context, ref, e)),
        Expanded(child: child),
      ]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: MediaQuery.sizeOf(context).width < 1100 ? 230 : 290,
          child: FocusTraversalGroup(
            child: _SideList(
              title: sideTitle ?? context.l10n.categories,
              entries: entries,
              selected: selected,
              onOpen: (e) => _open(context, ref, e),
              // Moving the focus is enough to browse (remote-first), except
              // into a locked category or away from an open page.
              onFocus: (e) {
                if (!e.locked && panelKey?.currentState?.canPop() != true) onSelect(e.key);
              },
            ),
          ),
        ),
        Expanded(child: FocusTraversalGroup(child: ContentPanel(navigatorKey: panelKey, child: child))),
      ],
    );
  }
}

/// Compact list with the size of each category and a filter behind the
/// magnifier.
class _SideList extends StatefulWidget {
  const _SideList({
    required this.title,
    required this.entries,
    required this.selected,
    required this.onOpen,
    required this.onFocus,
  });

  final String title;
  final List<CategoryEntry> entries;
  final String? selected;
  final ValueChanged<CategoryEntry> onOpen;
  final ValueChanged<CategoryEntry> onFocus;

  @override
  State<_SideList> createState() => _SideListState();
}

class _SideListState extends State<_SideList> {
  final _filter = TextEditingController();
  final _scroll = ScrollController();
  bool _filtering = false;

  @override
  void dispose() {
    _filter.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toggleFilter() => setState(() {
        _filtering = !_filtering;
        _filter.clear();
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final query = normalizeQuery(_filter.text);
    final entries =
        query.isEmpty ? widget.entries : widget.entries.where((e) => normalizeQuery(e.name).contains(query)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 18)),
            ),
          ),
          IconButton(
            tooltip: _filtering ? l.close : l.filterCategories,
            icon: Icon(_filtering ? Icons.close : Icons.search, size: 20),
            onPressed: _toggleFilter,
          ),
        ]),
      ),
      if (_filtering)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
          child: RemoteField(
            builder: (node, _) => TextField(
              focusNode: node,
              controller: _filter,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                hintText: l.filterCategories,
              ),
          ),
          ),
        ),
      const Padding(padding: EdgeInsets.only(right: 12), child: Divider()),
      Expanded(
        child: entries.isEmpty
            ? EmptyState(message: l.searchNoResult, icon: Icons.search_off)
            : Scrollbar(
                controller: _scroll,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(4, 8, 12, 16),
                    itemCount: entries.length,
                    itemBuilder: (_, i) => _SideRow(
                      entry: entries[i],
                      selected: entries[i].key == widget.selected,
                      onPressed: () => widget.onOpen(entries[i]),
                      onFocus: () => widget.onFocus(entries[i]),
                    ),
                  ),
                ),
              ),
      ),
    ]);
  }
}

class _SideRow extends StatelessWidget {
  const _SideRow({required this.entry, required this.selected, required this.onPressed, required this.onFocus});

  final CategoryEntry entry;
  final bool selected;
  final VoidCallback onPressed;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = splitDisplayName(entry.name);
    final color = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    return FocusCard(
      scale: 1.02,
      borderRadius: 12,
      autofocus: selected,
      selected: selected,
      onFocus: onFocus,
      onPressed: onPressed,
      semanticLabel: [name.title, if (entry.count != null) '${entry.count}', if (entry.locked) l.lockedCategory].join(', '),
      child: Container(
        // Mouse rows are compact; fingers and remotes need more (ERG-02).
        height: theme.platform == TargetPlatform.windows ? 38 : 48,
        decoration: selectedDecoration(scheme, selected, 10),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          if (entry.icon != null) ...[Icon(entry.icon, size: 18, color: color), const SizedBox(width: 8)],
          if (name.tag != null) ...[TagBadge(name.tag!, onImage: false), const SizedBox(width: 8)],
          Expanded(
            child: Text(
              name.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
          if (entry.locked)
            Icon(Icons.lock, size: 16, color: scheme.onSurfaceVariant)
          else if (entry.count != null) ...[const SizedBox(width: 6), CountBadge(entry.count!)],
        ]),
      ),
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
          color: theme.colorScheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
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
                  if (current?.count != null) CountBadge(current!.count!),
                  const SizedBox(width: 6),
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
            child: RemoteField(
              builder: (node, _) => TextField(
                focusNode: node,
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
                              if (entry.locked)
                                Icon(Icons.lock, size: 18, semanticLabel: l.lockedCategory)
                              else if (entry.count != null)
                                CountBadge(entry.count!),
                              if (isSelected) const SizedBox(width: 8),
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
