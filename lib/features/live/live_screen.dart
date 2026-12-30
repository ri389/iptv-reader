import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import '../common/category_browser.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';

const favoritesCategoryKey = '__favorites__';

/// Channels of a category with SD/HD/FHD/4K variants folded into one entry,
/// best quality first (DIR-09).
final liveChannelsProvider = StreamProvider.autoDispose.family<List<ChannelRow>, ({int accountId, String categoryId})>(
  (ref, arg) => ref
      .watch(databaseProvider)
      .watchChannelsIn(arg.accountId, arg.categoryId)
      .map(groupVariants),
);

List<ChannelRow> groupVariants(List<ChannelRow> channels) {
  final best = <String, ChannelRow>{};
  final order = <String>[];
  for (final c in channels) {
    final current = best[c.variantKey];
    if (current == null) {
      best[c.variantKey] = c;
      order.add(c.variantKey);
    } else if (c.qualityRank > current.qualityRank) {
      best[c.variantKey] = c;
    }
  }
  return [for (final k in order) best[k]!];
}

/// Favorite channels in the user's order; also the zapping order (FAV-03).
final favoriteChannelsProvider = FutureProvider.autoDispose.family<List<ChannelRow>, int>((ref, accountId) async {
  // PAR-03: favorites in a locked category stay out until the PIN is entered.
  final excluded = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.live)));
  final favs = await ref.watch(favoritesProvider(accountId).future);
  if (excluded == null) return const [];
  final db = ref.watch(databaseProvider);
  final out = <ChannelRow>[];
  for (final f in favs.where((f) => f.kind == ContentKind.live.index)) {
    final ch = await db.channelByKey(accountId, f.stableKey);
    if (ch != null && !excluded.contains(ch.categoryId)) out.add(ch);
  }
  return out;
});

final channelProgrammesProvider =
    FutureProvider.autoDispose.family<List<Programme>, ({AccountRow account, ChannelRow channel})>(
  (ref, arg) => ref.watch(contentServiceProvider).programmes(arg.account, arg.channel),
);

class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key, required this.account});

  final AccountRow account;

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = (accountId: widget.account.id, kind: ContentKind.live);
    final cats = ref.watch(visibleCategoriesProvider(scope));
    final favs = ref.watch(favoriteChannelsProvider(widget.account.id)).value ?? const [];

    return cats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (categories) {
        final entries = [
          if (favs.isNotEmpty) CategoryEntry(favoritesCategoryKey, l.favorites, icon: Icons.star),
          for (final c in categories) CategoryEntry(c.category.externalId, c.category.name, locked: c.locked),
        ];
        if (entries.isEmpty) return EmptyState(message: l.catalogLoading, icon: Icons.live_tv);
        final selected = defaultCategory(entries, _category);
        return CategoryBrowser(
          title: l.navLive,
          entries: entries,
          selected: selected,
          onSelect: (k) => setState(() => _category = k),
          child: selected == null
              ? EmptyState(message: l.lockedCategory, icon: Icons.lock)
              : _ChannelPane(account: widget.account, categoryKey: selected),
        );
      },
    );
  }
}

class _ChannelPane extends ConsumerWidget {
  const _ChannelPane({required this.account, required this.categoryKey});

  final AccountRow account;
  final String categoryKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final AsyncValue<List<ChannelRow>> channels = categoryKey == favoritesCategoryKey
        ? ref.watch(favoriteChannelsProvider(account.id))
        : ref.watch(liveChannelsProvider((accountId: account.id, categoryId: categoryKey)));
    final favKeys = ref.watch(favoriteKeysProvider(account.id));

    return channels.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (list) {
        if (list.isEmpty) return EmptyState(message: l.noChannels, icon: Icons.live_tv);
        return FocusTraversalGroup(
          child: ListView.builder(
            key: PageStorageKey('live-$categoryKey'),
            padding: EdgeInsets.symmetric(horizontal: pageGutter(context) - 4, vertical: 8),
            itemCount: list.length,
            itemExtent: 84, // PER-06: fixed extent, virtualised
            itemBuilder: (context, i) {
              final ch = list[i];
              final fav = favKeys.contains(favoriteKey(ContentKind.live, ch.externalId));
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ChannelTile(
                  account: account,
                  channel: ch,
                  favorite: fav,
                  onPressed: () => openPlayer(context, LivePlayRequest(account, channels: list, index: i)),
                  onLongPress: () async {
                    final added = await toggleFavorite(ref, account.id, ContentKind.live, ch.externalId);
                    if (context.mounted) showMessage(context, added ? l.favoriteAdded : l.favoriteRemoved);
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Logo, number, name and current programme (DIR-01, EPG-01).
class ChannelTile extends ConsumerWidget {
  const ChannelTile({
    super.key,
    required this.account,
    required this.channel,
    required this.onPressed,
    this.onLongPress,
    this.favorite = false,
    this.autofocus = false,
  });

  final AccountRow account;
  final ChannelRow channel;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final bool favorite;
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final programmes = ref.watch(channelProgrammesProvider((account: account, channel: channel))).value;
    final now = DateTime.now();
    final current = programmes?.where((p) => p.isOnAt(now)).firstOrNull;
    final name = splitDisplayName(channel.name);
    return FocusCard(
      scale: 1.02,
      autofocus: autofocus,
      onPressed: onPressed,
      onLongPress: onLongPress,
      semanticLabel: name.title,
      child: Container(
        color: theme.colorScheme.surfaceContainer,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            if (channel.number != null)
              SizedBox(
                width: 40,
                child: Text(
                  channel.number.toString(),
                  style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            NetImage(channel.logo, width: 72, height: 52, fit: BoxFit.contain, placeholderIcon: Icons.live_tv),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(name.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    if (favorite) Icon(Icons.star, size: 18, color: theme.colorScheme.primary),
                  ]),
                  if (current != null || name.tag != null || channel.archiveDays > 0) ...[
                    const SizedBox(height: 4),
                    Row(children: [
                      if (name.tag != null) ...[TagBadge(name.tag!, onImage: false), const SizedBox(width: 8)],
                      if (current != null)
                        Expanded(
                          child: Text(
                            '${formatTimeOfDay(context, current.start)}  ${current.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      // On this line, never beside the name: channels of one
                      // bouquet differ only by the end of their name.
                      if (channel.archiveDays > 0) ...[
                        if (current != null) const SizedBox(width: 8),
                        Icon(
                          Icons.history,
                          size: 16,
                          color: theme.colorScheme.secondary,
                          semanticLabel: current == null ? null : l.replayDays(channel.archiveDays),
                        ),
                        if (current == null) ...[
                          const SizedBox(width: 4),
                          Text(l.replayDays(channel.archiveDays), style: theme.textTheme.labelSmall),
                        ],
                      ],
                    ]),
                  ],
                  if (current != null) ...[
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: current.progressAt(now), minHeight: 2),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
