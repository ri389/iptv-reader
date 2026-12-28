import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/kinds.dart';
import '../../ui/widgets.dart';
import '../home/home_screen.dart';
import '../live/live_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../vod/vod_browser.dart';

/// Main menu: 6 entries at most (ERG-04). Side rail on TV, PC and tablets,
/// bottom bar on phones in portrait.
class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  int _index = 0;
  final _visited = <int>{0};

  void _select(int i) => setState(() {
        _index = i;
        _visited.add(i);
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final account = ref.watch(activeAccountProvider).value;
    final wide = MediaQuery.sizeOf(context).width >= 640;

    final destinations = [
      (Icons.home_outlined, Icons.home, l.navHome),
      (Icons.live_tv_outlined, Icons.live_tv, l.navLive),
      (Icons.movie_outlined, Icons.movie, l.navMovies),
      (Icons.video_library_outlined, Icons.video_library, l.navSeries),
      (Icons.search, Icons.search, l.navSearch),
      (Icons.settings_outlined, Icons.settings, l.navSettings),
    ];

    Widget page(int i) {
      if (account == null) return const SizedBox.shrink();
      return switch (i) {
        0 => HomeScreen(account: account, onOpenTab: _select),
        1 => LiveScreen(account: account),
        2 => VodBrowser(account: account, kind: ContentKind.movie),
        3 => VodBrowser(account: account, kind: ContentKind.series),
        4 => SearchScreen(account: account),
        _ => const SettingsScreen(),
      };
    }

    // Tabs are built on first visit and kept alive; hidden ones are
    // excluded from focus so the remote never lands in them.
    final body = Stack(
      children: [
        for (final i in _visited)
          Offstage(
            offstage: i != _index,
            child: ExcludeFocus(
              excluding: i != _index,
              child: TickerMode(enabled: i == _index, child: page(i)),
            ),
          ),
      ],
    );

    final content = Column(
      children: [
        if (account != null) _SyncBanner(accountId: account.id),
        Expanded(child: KeyedSubtree(key: ValueKey(account?.id), child: body)),
      ],
    );

    return PopScope(
      // Back goes to Home first; from Home it leaves the app (section 6).
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        body: SafeArea(
          child: wide
              ? Row(
                  children: [
                    FocusTraversalGroup(
                      child: NavigationRail(
                        selectedIndex: _index,
                        onDestinationSelected: _select,
                        labelType: NavigationRailLabelType.all,
                        groupAlignment: -0.6,
                        leading: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Icon(Icons.play_circle_fill_rounded, size: 36, color: Theme.of(context).colorScheme.primary),
                        ),
                        destinations: [
                          for (final d in destinations)
                            NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: FocusTraversalGroup(child: content)),
                  ],
                )
              : content,
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: _select,
                labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
                destinations: [
                  for (final d in destinations)
                    NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
                ],
              ),
      ),
    );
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
