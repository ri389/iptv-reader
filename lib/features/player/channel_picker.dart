import 'dart:async';

import 'package:flutter/services.dart';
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

/// Panel over the videos to choose a channel, among [accounts] only. With
/// [current], it opens on the channel being played, in the list it was
/// started from.
Future<LivePlayRequest?> pickChannel(
  BuildContext context, {
  required List<AccountRow> accounts,
  required AccountRow account,
  String? categoryId,
  LivePlayRequest? current,
}) => showGeneralDialog<LivePlayRequest>(
  context: context,
  barrierDismissible: true,
  barrierLabel: context.l10n.close,
  barrierColor: Colors.black38,
  transitionDuration: const Duration(milliseconds: 160),
  pageBuilder: (_, _, _) => _ChannelPicker(
    accounts: accounts,
    account: account,
    categoryId: current == null ? categoryId : _startingList(current),
    current: current,
  ),
  transitionBuilder: (_, a, _, child) => SlideTransition(
    position: Tween(begin: Offset(current == null ? 0.2 : -0.2, 0), end: Offset.zero).animate(a),
    child: FadeTransition(opacity: a, child: child),
  ),
);

/// The list being zapped: recent channels, results of a search...
const _currentList = ' current';

/// A list that is a category opens as such.
String _startingList(LivePlayRequest r) {
  final ids = {for (final c in r.channels) c.categoryId};
  return r.channels.length > 1 && ids.length == 1 ? ids.single : _currentList;
}

class _ChannelPicker extends ConsumerStatefulWidget {
  const _ChannelPicker({required this.accounts, required this.account, required this.categoryId, this.current});

  final List<AccountRow> accounts;
  final AccountRow account;
  final String? categoryId;
  final LivePlayRequest? current;

  @override
  ConsumerState<_ChannelPicker> createState() => _ChannelPickerState();
}

class _ChannelPickerState extends ConsumerState<_ChannelPicker> {
  late AccountRow _account = widget.account;
  late String? _category = widget.categoryId;
  Timer? _debounce;

  /// Null: the category is shown.
  List<ChannelRow>? _found;

  final _categoryFocus = FocusNode(debugLabel: 'category');
  ScrollController? _scroll;

  /// The list [_scroll] was made for.
  String? _scrolled;

  /// Opens near the channel being played.
  ScrollController _scrollFor(String list, int playing) {
    if (_scrolled != list) {
      final old = _scroll;
      if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      _scrolled = list;
      _scroll = ScrollController(initialScrollOffset: (playing - 2).clamp(0, 1 << 20) * _rowHeight);
    }
    return _scroll!;
  }

  static const _rowHeight = 80.0;

  @override
  void dispose() {
    _scroll?.dispose();
    _categoryFocus.dispose();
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
    final current = widget.current?.account.id == _account.id ? widget.current : null;
    final keys = [if (current != null) _currentList, if (favorites.isNotEmpty) favoritesCategoryKey, for (final c in categories) c.externalId];
    final selected = keys.contains(_category) ? _category : keys.firstOrNull;
    final AsyncValue<List<ChannelRow>> channels = switch (selected) {
      null => const AsyncData([]),
      _currentList => AsyncData(current!.channels),
      favoritesCategoryKey => AsyncData(favorites),
      final id => ref.watch(liveChannelsProvider((accountId: _account.id, categoryId: id))),
    };
    final cramped = MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom < 300;
    return Align(
      alignment: widget.current == null ? Alignment.centerRight : Alignment.centerLeft,
      child: Material(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.96),
        child: SizedBox(
          width: MediaQuery.sizeOf(context).width.clamp(280.0, 440.0),
          height: double.infinity,
          child: SafeArea(
            left: widget.current != null,
            right: widget.current == null,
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
                    focusNode: _categoryFocus,
                    value: selected,
                    items: {
                      if (current != null) _currentList: l.currentList,
                      if (favorites.isNotEmpty) favoritesCategoryKey: l.favorites,
                      for (final c in categories) c.externalId: _label(c.name),
                    },
                    onChanged: (id) => setState(() => _category = id),
                  ),
                const SizedBox(height: 4),
                Expanded(
                  child: _found != null
                      ? _list(_found!, 'found')
                      : channels.when(
                          loading: () => const Center(child: CircularProgressIndicator()),
                          error: (e, _) => EmptyState(message: failureMessage(l, e)),
                          data: (list) => _list(list, '${_account.id} $selected'),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(List<ChannelRow> list, String key) {
    if (list.isEmpty) {
      return SingleChildScrollView(child: EmptyState(message: context.l10n.noChannels, icon: Icons.live_tv));
    }
    final on = widget.current;
    final playing = on == null ? -1 : list.indexWhere((c) => c.id == on.channels[on.index].id);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, e) {
        // From the middle of a long list, the category is one press away.
        if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.arrowLeft || _found != null) {
          return KeyEventResult.ignored;
        }
        _categoryFocus.requestFocus();
        return KeyEventResult.handled;
      },
      child: ListView.builder(
        key: ValueKey(key),
        controller: _scrollFor(key, playing),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        itemCount: list.length,
        itemExtent: _rowHeight,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: ChannelTile(
            account: _account,
            channel: list[i],
            playing: i == playing,
            autofocus: i == (playing < 0 ? 0 : playing) && _found == null,
            onPressed: () => _choose(list, i),
          ),
        ),
      ),
    );
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice({required this.value, required this.items, required this.onChanged, this.focusNode});

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
    child: DropdownButton<T>(
      focusNode: focusNode,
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
