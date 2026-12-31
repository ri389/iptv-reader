import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/widgets.dart';
import 'pin_dialogs.dart';

/// Hide (DIR-08) or lock (PAR-02) categories, per profile, reversible.
class CategoryPrefsScreen extends ConsumerWidget {
  const CategoryPrefsScreen({super.key, required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.manageCategories),
          bottom: TabBar(
            isScrollable: MediaQuery.sizeOf(context).width < 600,
            tabAlignment: MediaQuery.sizeOf(context).width < 600 ? TabAlignment.start : null,
            tabs: [Tab(text: l.channels), Tab(text: l.movies), Tab(text: l.series), Tab(text: l.hiddenChannels)],
          ),
        ),
        body: TabBarView(children: [
          for (final k in [ContentKind.live, ContentKind.movie, ContentKind.series]) _KindList(account: account, kind: k),
          _HiddenChannels(account: account),
        ]),
      ),
    );
  }
}

/// Channels hidden one by one, to bring back (DIR-08).
class _HiddenChannels extends ConsumerWidget {
  const _HiddenChannels({required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final rows = [
      for (final h in ref.watch(hiddenChannelsProvider).value ?? const <HiddenChannelRow>[])
        if (h.accountId == account.id) h,
    ];
    if (rows.isEmpty) return EmptyState(message: l.noHiddenChannels, icon: Icons.visibility_outlined);
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (_, i) => ListTile(
        leading: const Icon(Icons.live_tv_outlined),
        title: Text(splitDisplayName(rows[i].name).title),
        trailing: TextButton(
          onPressed: () => ref.read(databaseProvider).showChannel(rows[i]),
          child: Text(l.showAgain),
        ),
      ),
    );
  }
}

class _KindList extends ConsumerWidget {
  const _KindList({required this.account, required this.kind});

  final AccountRow account;
  final ContentKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final cats = ref.watch(categoriesProvider((accountId: account.id, kind: kind))).value ?? const [];
    final prefs = ref.watch(categoryPrefsProvider).value ?? const [];
    final hasPin = ref.watch(hasPinProvider).value ?? false;
    final byKey = {
      for (final p in prefs.where((p) => p.accountId == account.id && p.kind == kind.index)) p.categoryKey: p,
    };
    final db = ref.read(databaseProvider);
    final profile = ref.read(activeProfileIdProvider);

    return ListView.builder(
      itemCount: cats.length,
      itemBuilder: (context, i) {
        final c = cats[i];
        final s = categoryState(c, byKey[c.externalId]);
        return ListTile(
          title: Text(c.name),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(l.hiddenLabel),
            Switch(
              value: s.hidden,
              onChanged: (v) => db.setCategoryPref(
                profileId: profile,
                accountId: account.id,
                kind: kind,
                categoryKey: c.externalId,
                hidden: v,
              ),
            ),
            const SizedBox(width: 16),
            Text(l.lockedLabel),
            Switch(
              value: s.locked,
              onChanged: (v) async {
                if (v && !hasPin) {
                  showMessage(context, l.pinNeededFirst);
                  return;
                }
                await db.setCategoryPref(
                  profileId: profile,
                  accountId: account.id,
                  kind: kind,
                  categoryKey: c.externalId,
                  locked: v,
                );
              },
            ),
          ]),
        );
      },
    );
  }
}
