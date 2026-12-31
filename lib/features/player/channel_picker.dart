import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/search.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/remote_field.dart';
import '../../ui/widgets.dart';
import '../live/live_screen.dart';
import 'play_request.dart';

/// Panel over the videos to choose a channel, among [accounts] only.
Future<LivePlayRequest?> pickChannel(
  BuildContext context, {
  required List<AccountRow> accounts,
  required AccountRow account,
  String? categoryId,
}) => showGeneralDialog<LivePlayRequest>(
  context: context,
  barrierDismissible: true,
  barrierLabel: context.l10n.close,
  barrierColor: Colors.black38,
  transitionDuration: const Duration(milliseconds: 160),
  pageBuilder: (_, _, _) => _ChannelPicker(accounts: accounts, account: account, categoryId: categoryId),
  transitionBuilder: (_, a, _, child) => SlideTransition(
    position: Tween(begin: const Offset(0.2, 0), end: Offset.zero).animate(a),
    child: FadeTransition(opacity: a, child: child),
  ),
);

class _ChannelPicker extends ConsumerStatefulWidget {
  const _ChannelPicker({required this.accounts, required this.account, required this.categoryId});

  final List<AccountRow> accounts;
  final AccountRow account;
  final String? categoryId;

  @override
  ConsumerState<_ChannelPicker> createState() => _ChannelPickerState();
}

class _ChannelPickerState extends ConsumerState<_ChannelPicker> {
  late AccountRow _account = widget.account;
  late String? _category = widget.categoryId;
  Timer? _debounce;

  /// Null: the category is shown.
  List<ChannelRow>? _found;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  String _query = '';

  void _search(String text) {
    _query = normalizeQuery(text);
    _debounce?.cancel();
    if (_query.length < 2) {
      setState(() => _found = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), _runSearch);
  }

  Future<void> _runSearch() async {
    final (query, account) = (_query, _account);
    // Null while loading: nothing locked may show up (PAR-03).
    final excluded = ref.read(excludedCategoriesProvider((accountId: account.id, kind: ContentKind.live)));
    if (excluded == null) return;
    final list = await ref.read(databaseProvider).searchChannels(account.id, query, excluded, limit: 80);
    if (mounted && query == _query && account == _account) {
      final hidden = ref.read(hiddenKeysProvider(account.id));
      setState(() => _found = groupVariants([for (final c in list) if (!hidden.contains(c.variantKey)) c]));
    }
  }

  void _choose(List<ChannelRow> list, int i) =>
      Navigator.pop(context, LivePlayRequest(_account, channels: list, index: i));

  static String _label(String name) {
    final (:tag, :title) = splitDisplayName(name);
    return tag == null ? title : '$tag · $title';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = (accountId: _account.id, kind: ContentKind.live);
    ref.watch(excludedCategoriesProvider(scope));
    ref.watch(hiddenKeysProvider(_account.id));
    final favorites = ref.watch(favoriteChannelsProvider(_account.id)).value ?? const <ChannelRow>[];
    final categories = [
      for (final c in ref.watch(visibleCategoriesProvider(scope)).value ?? const [])
        if (!c.locked) c.category,
    ];
    final keys = [if (favorites.isNotEmpty) favoritesCategoryKey, for (final c in categories) c.externalId];
    final selected = keys.contains(_category) ? _category : keys.firstOrNull;
    final AsyncValue<List<ChannelRow>> channels = switch (selected) {
      null => const AsyncData([]),
      favoritesCategoryKey => AsyncData(favorites),
      final id => ref.watch(liveChannelsProvider((accountId: _account.id, categoryId: id))),
    };
    final cramped = MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom < 300;
    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
        child: SizedBox(
          width: MediaQuery.sizeOf(context).width.clamp(280.0, 440.0),
          height: double.infinity,
          child: SafeArea(
            left: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 4, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: RemoteField(
                          builder: (node, _) => TextField(
                            focusNode: node,
                            onChanged: _search,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: l.searchChannel,
                              prefixIcon: const Icon(Icons.search_rounded),
                              isDense: true,
                            ),
                        ),
                        ),
                      ),
                      IconButton(
                        tooltip: l.close,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                // Leaves the room to the results above the keyboard of a phone.
                if (widget.accounts.length > 1 && (_found == null || !cramped))
                  _Choice<int>(
                    value: _account.id,
                    items: {for (final a in widget.accounts) a.id: a.name},
                    onChanged: (id) {
                      setState(() {
                        _account = widget.accounts.firstWhere((a) => a.id == id);
                        _found = null;
                      });
                      if (_query.length >= 2) unawaited(_runSearch());
                    },
                  ),
                if (_found == null && selected != null)
                  _Choice<String>(
                    value: selected,
                    items: {
                      if (favorites.isNotEmpty) favoritesCategoryKey: l.favorites,
                      for (final c in categories) c.externalId: _label(c.name),
                    },
                    onChanged: (id) => setState(() => _category = id),
                  ),
                const SizedBox(height: 4),
                Expanded(
                  child: _found != null
                      ? _list(_found!)
                      : channels.when(
                          loading: () => const Center(child: CircularProgressIndicator()),
                          error: (e, _) => EmptyState(message: failureMessage(l, e)),
                          data: _list,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(List<ChannelRow> list) => list.isEmpty
      ? SingleChildScrollView(child: EmptyState(message: context.l10n.noChannels, icon: Icons.live_tv))
      : ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          itemCount: list.length,
          itemExtent: 80,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: ChannelTile(
              account: _account,
              channel: list[i],
              autofocus: i == 0 && _found == null,
              onPressed: () => _choose(list, i),
            ),
          ),
        );
}

class _Choice<T> extends StatelessWidget {
  const _Choice({required this.value, required this.items, required this.onChanged});

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
    child: DropdownButton<T>(
      value: value,
      isExpanded: true,
      menuMaxHeight: 420,
      underline: const SizedBox.shrink(),
      items: [
        for (final e in items.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );
}
