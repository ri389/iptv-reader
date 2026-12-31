import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../common/catalog_empty.dart';
import '../common/category_browser.dart';
import '../player/inline_player.dart';
import '../player/mobile_data.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';
import 'channel_sheet.dart';
import 'programme_sheet.dart';

const favoritesCategoryKey = '__favorites__';

/// Channels of a category with SD/HD/FHD/4K variants folded into one entry,
/// best quality first (DIR-09).
final liveChannelsProvider = StreamProvider.autoDispose.family<List<ChannelRow>, ({int accountId, String categoryId})>(
  (ref, arg) {
    final hidden = ref.watch(hiddenKeysProvider(arg.accountId));
    final light = ref.watch(dataSaverProvider).value ?? false;
    return ref.watch(databaseProvider).watchChannelsIn(arg.accountId, arg.categoryId).map(
        (list) => groupVariants([for (final c in list) if (!hidden.contains(c.variantKey)) c], light: light));
  },
);

/// [light] keeps the smallest quality of each channel instead of the best.
List<ChannelRow> groupVariants(List<ChannelRow> channels, {bool light = false}) {
  // Unlabelled channels (0) come after SD and before HD.
  int weight(ChannelRow c) => c.qualityRank == 0 ? 15 : c.qualityRank * 10;
  final best = <String, ChannelRow>{};
  final order = <String>[];
  for (final c in channels) {
    final current = best[c.variantKey];
    if (current == null) {
      best[c.variantKey] = c;
      order.add(c.variantKey);
    } else if (light ? weight(c) < weight(current) : c.qualityRank > current.qualityRank) {
      best[c.variantKey] = c;
    }
  }
  return [for (final k in order) best[k]!];
}

/// Favorite channels in the user's order; also the zapping order (FAV-03).
final favoriteChannelsProvider = FutureProvider.autoDispose.family<List<ChannelRow>, int>((ref, accountId) async {
  // PAR-03: favorites in a locked category stay out until the PIN is entered.
  final excluded = ref.watch(excludedCategoriesProvider((accountId: accountId, kind: ContentKind.live)));
  final hidden = ref.watch(hiddenKeysProvider(accountId));
  final favs = await ref.watch(favoritesProvider(accountId).future);
  if (excluded == null) return const [];
  final db = ref.watch(databaseProvider);
  final out = <ChannelRow>[];
  for (final f in favs.where((f) => f.kind == ContentKind.live.index)) {
    final ch = await db.channelByKey(accountId, f.stableKey);
    if (ch != null && !excluded.contains(ch.categoryId) && !hidden.contains(ch.variantKey)) out.add(ch);
  }
  return out;
});

final channelProgrammesProvider =
    FutureProvider.autoDispose.family<List<Programme>, ({AccountRow account, ChannelRow channel})>(
  (ref, arg) async {
    final content = ref.watch(contentServiceProvider);
    final kept = content.keptProgrammes(arg.account, arg.channel);
    if (kept != null) return kept;
    // One request per channel: those only scrolled past are not worth it.
    var gone = false;
    ref.onDispose(() => gone = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (gone) return const [];
    return content.programmes(arg.account, arg.channel);
  },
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
    final counts = ref.watch(categoryCountsProvider(scope)).value ?? const {};

    return cats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(message: failureMessage(l, e)),
      data: (categories) {
        final entries = [
          if (favs.isNotEmpty) CategoryEntry(favoritesCategoryKey, l.favorites, icon: Icons.favorite, count: favs.length),
          for (final c in categories)
            CategoryEntry(
              c.category.externalId,
              c.category.name,
              locked: c.locked,
              count: counts[c.category.externalId],
            ),
        ];
        if (entries.isEmpty) return CatalogEmpty(account: widget.account, icon: Icons.live_tv);
        final selected = defaultCategory(entries, _category);
        return CategoryBrowser(
          sideTitle: l.liveCategories,
          panelKey: ref.watch(panelKeyProvider((accountId: widget.account.id, tab: AppTab.live))),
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

/// Channels of a category, with the player beside them (wide) or above them
/// (phones). On a TV the player takes the whole screen.
class _ChannelPane extends ConsumerStatefulWidget {
  const _ChannelPane({required this.account, required this.categoryKey});

  final AccountRow account;
  final String categoryKey;

  @override
  ConsumerState<_ChannelPane> createState() => _ChannelPaneState();
}

class _ChannelPaneState extends ConsumerState<_ChannelPane> {
  final _player = GlobalKey<InlinePlayerState>();
  LivePlayRequest? _playing;

  ChannelRow? get _channel => _playing?.channels[_playing!.index];

  Future<void> _play(List<ChannelRow> list, int index) async {
    final request = LivePlayRequest(widget.account, channels: list, index: index);
    if (ref.read(isTvProvider)) {
      await openPlayer(context, request);
    } else if (_channel?.id == list[index].id) {
      // Choosing the channel already playing enlarges it.
      await _player.currentState?.goFullscreen();
    } else if (await confirmMobileData(context, request: request) && mounted) {
      setState(() => _playing = request);
    }
  }

  Widget _list(BuildContext context, List<ChannelRow> list, {required bool columns}) {
    final account = widget.account;
    final favKeys = ref.watch(favoriteKeysProvider(account.id));
    return FocusTraversalGroup(
      child: GridView.builder(
        key: PageStorageKey('live-${widget.categoryKey}'),
        padding: EdgeInsets.symmetric(horizontal: pageGutter(context) - 4, vertical: 12),
        // PER-06: fixed extent, virtualised
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: columns ? 520 : 4000,
          mainAxisExtent: 80,
          mainAxisSpacing: 6,
          crossAxisSpacing: 10,
        ),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final ch = list[i];
          return ChannelTile(
            account: account,
            channel: ch,
            favorite: favKeys.contains(favoriteKey(ContentKind.live, ch.externalId)),
            playing: ch.id == _channel?.id,
            onPressed: () => _play(list, i),
            onLongPress: () => showChannelSheet(context, ch),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final account = widget.account;
    final AsyncValue<List<ChannelRow>> channels = widget.categoryKey == favoritesCategoryKey
        ? ref.watch(favoriteChannelsProvider(account.id))
        : ref.watch(liveChannelsProvider((accountId: account.id, categoryId: widget.categoryKey)));

    return LayoutBuilder(builder: (context, c) {
      final beside = c.maxWidth >= 720;
      Widget list({required bool columns}) => channels.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => EmptyState(message: failureMessage(l, e)),
            data: (list) => list.isEmpty
                ? EmptyState(message: l.noChannels, icon: Icons.live_tv)
                : _list(context, list, columns: columns),
          );
      final playing = _playing;
      if (playing == null) return list(columns: beside);
      final player = InlinePlayer(
        key: _player,
        card: beside,
        request: playing,
        onRequest: (r) => setState(() => _playing = r as LivePlayRequest),
        onClose: () => setState(() => _playing = null),
      );
      if (!beside) return Column(children: [player, Expanded(child: list(columns: false))]);
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: c.maxWidth < 1000 ? 280 : 360, child: list(columns: false)),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(4, 16, 20, 24), children: [
            player,
            const SizedBox(height: 16),
            _Schedule(account: account, channel: _channel!),
          ]),
        ),
      ]);
    });
  }
}

/// What is on now and next, under the player.
class _Schedule extends ConsumerWidget {
  const _Schedule({required this.account, required this.channel});

  final AccountRow account;
  final ChannelRow channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final now = DateTime.now();
    final all = ref.watch(channelProgrammesProvider((account: account, channel: channel))).value ?? const [];
    final reminders = ref.watch(reminderKeysProvider);
    final upcoming = all.where((p) => p.end.isAfter(now)).take(8).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l.programmeInfo, style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      if (upcoming.isEmpty)
        Text(l.noEpg, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      for (final p in upcoming)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(children: [
            SizedBox(
              width: 64,
              child: Text(
                formatTimeOfDay(context, p.start),
                style: theme.textTheme.labelLarge?.copyWith(
                    color: p.isOnAt(now) ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: Text(
                p.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: p.isOnAt(now) ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium,
              ),
            ),
            if (p.start.isAfter(now))
              () {
                final reminded = reminders.contains(reminderKey(channel.accountId, channel.externalId, p.start));
                return IconButton(
                  tooltip: reminded ? l.reminderRemove : l.reminderSet,
                  icon: ReminderIcon(reminded: reminded),
                  onPressed: () => toggleReminder(context, ref, channel, p),
                );
              }()
            else
              const SizedBox(height: 40),
          ]),
        ),
    ]);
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
    this.playing = false,
    this.autofocus = false,
  });

  final AccountRow account;
  final ChannelRow channel;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final bool favorite;

  /// This channel is in the player next to the list.
  final bool playing;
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
      selected: playing,
      child: Container(
        decoration:
            selectedDecoration(theme.colorScheme, playing, 12) ?? BoxDecoration(color: theme.colorScheme.surfaceContainer),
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
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetImage(channel.logo, width: 68, height: 48, fit: BoxFit.contain, placeholderIcon: Icons.live_tv),
            ),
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
                    if (playing) Icon(Icons.graphic_eq_rounded, size: 18, color: theme.colorScheme.primary),
                    if (favorite) Icon(Icons.favorite, size: 16, color: theme.colorScheme.primary),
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
