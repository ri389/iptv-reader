import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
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
  final favs = await ref.watch(favoritesProvider(accountId).future);
  final db = ref.watch(databaseProvider);
  final out = <ChannelRow>[];
  for (final f in favs.where((f) => f.kind == ContentKind.live.index)) {
    final ch = await db.channelByKey(accountId, f.stableKey);
    if (ch != null) out.add(ch);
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
        final entries = <(String, String)>[
          if (favs.isNotEmpty) (favoritesCategoryKey, l.favorites),
          for (final c in categories) (c.externalId, c.name),
        ];
        if (entries.isEmpty) return EmptyState(message: l.catalogLoading, icon: Icons.live_tv);
        final selected = entries.any((e) => e.$1 == _category) ? _category! : entries.first.$1;
        final wide = MediaQuery.sizeOf(context).width >= 720;

        final channelPane = _ChannelPane(account: widget.account, categoryKey: selected);
        if (!wide) {
          return Column(children: [
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ChoiceChip(
                  label: Text(entries[i].$2),
                  selected: entries[i].$1 == selected,
                  onSelected: (_) => setState(() => _category = entries[i].$1),
                ),
              ),
            ),
            Expanded(child: channelPane),
          ]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 280,
              child: FocusTraversalGroup(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  itemCount: entries.length,
                  itemBuilder: (_, i) {
                    final (key, name) = entries[i];
                    final isSel = key == selected;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: FocusCard(
                        scale: 1.02,
                        autofocus: i == 0,
                        // Moving the focus is enough to browse (remote-first).
                        onFocus: () => setState(() => _category = key),
                        onPressed: () => setState(() => _category = key),
                        semanticLabel: name,
                        child: Container(
                          color: isSel ? Theme.of(context).colorScheme.secondaryContainer : null,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(children: [
                            if (key == favoritesCategoryKey) ...[const Icon(Icons.star, size: 18), const SizedBox(width: 8)],
                            Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: channelPane),
          ],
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
            padding: const EdgeInsets.all(12),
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
    return FocusCard(
      scale: 1.02,
      autofocus: autofocus,
      onPressed: onPressed,
      onLongPress: onLongPress,
      semanticLabel: channel.name,
      child: Container(
        color: theme.colorScheme.surfaceContainer,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Text(channel.number?.toString() ?? '', style: theme.textTheme.bodySmall),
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
                      child: Text(channel.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
                    ),
                    if (channel.archiveDays > 0) ...[
                      Icon(Icons.history, size: 16, color: theme.colorScheme.secondary),
                      const SizedBox(width: 4),
                      Text(l.replayDays(channel.archiveDays), style: theme.textTheme.labelSmall),
                      const SizedBox(width: 8),
                    ],
                    if (favorite) Icon(Icons.star, size: 18, color: theme.colorScheme.primary),
                  ]),
                  if (current != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${formatTimeOfDay(context, current.start)}  ${current.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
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
