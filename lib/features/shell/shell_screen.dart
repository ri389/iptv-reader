import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/search.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/app_logo.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../home/home_screen.dart';
import '../library/library_screen.dart';
import '../live/live_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../vod/vod_browser.dart';
import 'search_field.dart';
import 'top_bar.dart';

/// Main menu: 6 entries at most (ERG-04). Icon rail on TV, PC and tablets,
/// bottom bar on phones. The search bar is at the top everywhere.
class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  AppTab _tab = AppTab.home;
  final _visited = <AppTab>{AppTab.home};
  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'search');
  String _query = '';

  /// Searches the current section only, until the user widens it.
  bool _scoped = true;

  static const _phoneTabs = [
    AppTab.home, AppTab.live, AppTab.movies, AppTab.series, AppTab.library, //
  ];

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  ContentKind? get _scope => !_scoped
      ? null
      : switch (_tab) {
          AppTab.live => ContentKind.live,
          AppTab.movies => ContentKind.movie,
          AppTab.series => ContentKind.series,
          _ => null,
        };

  void _publish(AppTab tab) => ref.read(visibleTabProvider.notifier).show(tab);

  void _select(AppTab tab) {
    _search.clear();
    // Choosing the section again closes the page opened in it.
    if (tab == _tab) _panel(tab)?.popUntil((r) => r.isFirst);
    setState(() {
      _query = '';
      _scoped = true;
      _tab = tab;
      _visited.add(tab);
    });
    _publish(tab);
  }

  void _onQuery(String text) {
    final q = normalizeQuery(text);
    if (q == _query) return;
    _panel(AppTab.search)?.popUntil((r) => r.isFirst);
    setState(() => _query = q);
    _publish(q.isEmpty ? _tab : AppTab.search);
  }

  void _clearSearch() {
    _search.clear();
    _onQuery('');
  }

  void _openSettings() {
    ref.read(playerSlotProvider).close?.call();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
  }

  NavigatorState? _panel(AppTab tab) {
    final account = ref.read(activeAccountProvider).value;
    if (account == null) return null;
    return ref.read(panelKeyProvider((accountId: account.id, tab: tab))).currentState;
  }

  /// Closes the player, then the open page, then the search, then goes Home;
  /// from Home it leaves the app (section 6).
  void _back() {
    final closePlayer = ref.read(playerSlotProvider).close;
    if (closePlayer != null) {
      closePlayer();
      return;
    }
    final searching = _query.isNotEmpty;
    final panel = _panel(searching ? AppTab.search : _tab);
    if (panel != null && panel.canPop()) {
      panel.pop();
    } else if (searching) {
      _clearSearch();
      _searchFocus.unfocus();
      setState(() => _scoped = true);
    } else if (_tab != AppTab.home) {
      _select(AppTab.home);
    } else if (Theme.of(context).platform == TargetPlatform.android) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final account = ref.watch(activeAccountProvider).value;
    final wide = isWide(context);
    // Settings are a page of their own on phones, not a section.
    if (!wide && _tab == AppTab.settings) _tab = AppTab.home;
    final searching = _query.isNotEmpty;

    Widget page(AppTab t) {
      if (account == null) return const SizedBox.shrink();
      final content = switch (t) {
        AppTab.home => HomeScreen(account: account, onOpenLive: () => _select(AppTab.live)),
        AppTab.live => LiveScreen(account: account),
        AppTab.movies => VodBrowser(key: const ValueKey('movies'), account: account, kind: ContentKind.movie),
        AppTab.series => VodBrowser(key: const ValueKey('series'), account: account, kind: ContentKind.series),
        // Shown over the sections, never as one of them.
        AppTab.search => const SizedBox.shrink(),
        AppTab.library => LibraryScreen(account: account),
        AppTab.settings => const SettingsScreen(),
      };
      // The browsers draw their own panel, next to their categories.
      final own = t == AppTab.live || t == AppTab.movies || t == AppTab.series;
      if (!wide || own) return content;
      return ContentPanel(
        navigatorKey: ref.watch(panelKeyProvider((accountId: account.id, tab: t))),
        child: content,
      );
    }

    // Tabs are built on first visit and kept alive; hidden ones are
    // excluded from focus so the remote never lands in them.
    Widget layer(Widget child, {required bool visible, required Key key}) => Offstage(
          key: key,
          offstage: !visible,
          child: ExcludeFocus(excluding: !visible, child: TickerMode(enabled: visible, child: child)),
        );
    Widget results(AccountRow account) {
      final found = _scope == null || _scope == ContentKind.live
          ? SearchResults(account: account, query: _query, channelsOnly: _scope == ContentKind.live)
          : VodSearchResults(account: account, kind: _scope!, query: _query);
      if (!wide) return found;
      return ContentPanel(
        navigatorKey: ref.watch(panelKeyProvider((accountId: account.id, tab: AppTab.search))),
        child: found,
      );
    }

    final body = Stack(
      fit: StackFit.expand,
      children: [
        for (final t in {..._visited, _tab})
          if (wide || t != AppTab.settings)
            layer(page(t), visible: t == _tab && !searching, key: ValueKey(t)),
        if (searching && account != null) results(account),
      ],
    );

    final content = Column(
      children: [
        if (account != null) _SyncBanner(accountId: account.id),
        Expanded(child: KeyedSubtree(key: ValueKey(account?.id), child: body)),
      ],
    );

    final destinations = {
      AppTab.home: (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, l.navHome),
      AppTab.live: (Icons.live_tv_outlined, Icons.live_tv_rounded, l.navLive),
      AppTab.movies: (Icons.movie_outlined, Icons.movie_rounded, l.navMovies),
      AppTab.series: (Icons.video_library_outlined, Icons.video_library_rounded, l.navSeries),
      AppTab.library: (Icons.favorite_outline_rounded, Icons.favorite_rounded, wide && !ref.watch(isTvProvider) ? l.favoritesAndHistory : l.favorites),
      AppTab.settings: (Icons.settings_outlined, Icons.settings_rounded, l.navSettings),
    };

    final search = SearchField(
      controller: _search,
      focusNode: _searchFocus,
      scopeLabel: _scope == null ? null : destinations[_tab]!.$3,
      onRemoveScope: () => setState(() => _scoped = false),
      onQuery: _onQuery,
      onClear: _clearSearch,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
            _searchFocus.requestFocus();
          },
          // Alt+left: the PC habit for "back".
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _back,
        },
        child: Scaffold(
          body: SafeArea(
            child: wide
                ? Row(
                    children: [
                      FocusTraversalGroup(
                        child: _Rail(destinations: destinations, selected: _tab, onSelect: _select),
                      ),
                      Expanded(
                        child: Column(children: [
                          FocusTraversalGroup(
                            child: TopBar(
                              account: account,
                              search: search,
                              onBack: _back,
                            ),
                          ),
                          Expanded(child: FocusTraversalGroup(child: content)),
                        ]),
                      ),
                    ],
                  )
                : Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                      child: Row(children: [
                        Expanded(child: search),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: l.navSettings,
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: _openSettings,
                        ),
                      ]),
                    ),
                    Expanded(child: content),
                  ]),
          ),
          bottomNavigationBar: wide
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                  ),
                  child: NavigationBar(
                    selectedIndex: _phoneTabs.indexOf(_tab),
                    onDestinationSelected: (i) => _select(_phoneTabs[i]),
                    labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
                    destinations: [
                      for (final t in _phoneTabs)
                        NavigationDestination(
                          icon: Icon(destinations[t]!.$1),
                          selectedIcon: Icon(destinations[t]!.$2),
                          label: destinations[t]!.$3,
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Slim icon menu. The three catalogs sit together in their own group.
class _Rail extends ConsumerWidget {
  const _Rail({required this.destinations, required this.selected, required this.onSelect});

  /// Up and down stay in the menu: from its last entry, the arrow would jump
  /// to whatever is lower in the page.
  static KeyEventResult _onKey(FocusNode menu, KeyEvent e) {
    final step = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (step == 0 || e is KeyUpEvent) return KeyEventResult.ignored;
    final entries = menu.traversalDescendants.toList()..sort((a, b) => a.rect.top.compareTo(b.rect.top));
    final now = entries.indexWhere((n) => n.hasFocus);
    if (now < 0) return KeyEventResult.ignored;
    entries[(now + step).clamp(0, entries.length - 1)].requestFocus();
    return KeyEventResult.handled;
  }

  final Map<AppTab, (IconData, IconData, String)> destinations;
  final AppTab selected;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    // Nothing hovers on a TV: names are written under the icons there.
    final labels = ref.watch(isTvProvider);
    Widget button(AppTab t) => _RailButton(
          icon: t == selected ? destinations[t]!.$2 : destinations[t]!.$1,
          label: destinations[t]!.$3,
          showLabel: labels,
          selected: t == selected,
          onPressed: () => onSelect(t),
        );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: SizedBox(
        width: labels ? 96 : 76,
        child: Column(children: [
        const SizedBox(height: 14),
        const AppLogo(),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                button(AppTab.home),
                const SizedBox(height: 6),
                button(AppTab.library),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    button(AppTab.live),
                    const SizedBox(height: 6),
                    button(AppTab.movies),
                    const SizedBox(height: 6),
                    button(AppTab.series),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        button(AppTab.settings),
        const SizedBox(height: 14),
      ]),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.label,
    required this.showLabel,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool showLabel;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final button = FocusCard(
      borderRadius: 16,
      scale: 1.06,
      onPressed: onPressed,
      semanticLabel: label,
      selected: selected,
      child: Container(
        width: showLabel ? 74 : 48,
        height: showLabel ? 56 : 46,
        decoration: selectedDecoration(scheme, selected, 13),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 24, color: color),
          if (showLabel)
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
        ]),
      ),
    );
    return showLabel ? button : Tooltip(message: label, child: button);
  }
}

/// Visible progress of a background refresh (SYN-01).
class _SyncBanner extends ConsumerWidget {
  const _SyncBanner({required this.accountId});

  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(syncProgressProvider(accountId)).value;
    if (p == null) return const SizedBox.shrink();
    final l = context.l10n;
    if (p.done && p.failure != null) {
      return MaterialBanner(
        content: Text('${l.syncFailed} ${failureMessage(l, p.failure!)}'),
        actions: [
          TextButton(onPressed: () => ref.read(syncServiceProvider).sync(accountId), child: Text(l.retry)),
        ],
      );
    }
    if (p.done) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Expanded(child: LinearProgressIndicator(value: p.progress <= 0 ? null : p.progress)),
          const SizedBox(width: 12),
          Text(l.syncing((p.progress * 100).round())),
        ],
      ),
    );
  }
}
