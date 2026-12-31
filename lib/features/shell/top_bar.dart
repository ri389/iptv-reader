import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/tv_pointer_button.dart';
import '../../ui/widgets.dart';
import '../accounts/add_account_screen.dart';

/// Back, current account and search, above every section on wide screens.
class TopBar extends ConsumerWidget {
  const TopBar({super.key, required this.account, required this.search, required this.onBack});

  final AccountRow? account;
  final Widget search;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final account = this.account;
    final compact = MediaQuery.sizeOf(context).width < 1100;
    final sync = account == null ? null : ref.watch(syncProgressProvider(account.id)).value;
    final syncing = sync != null && !sync.done;

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 16, 10),
      child: Row(children: [
        IconButton(
          tooltip: l.back,
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: onBack,
        ),
        const SizedBox(width: 8),
        SizedBox(width: compact ? 200 : 280, child: _AccountMenu(account: account)),
        const SizedBox(width: 14),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: search,
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (account != null)
          IconButton(
            tooltip: l.refresh,
            onPressed: syncing ? null : () => unawaited(ref.read(syncServiceProvider).sync(account.id)),
            icon: syncing
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Icon(Icons.refresh_rounded),
          ),
        if (ref.watch(isTvProvider)) const TvPointerButton(),
      ]),
    );
  }
}

/// Current account with its state; opens the list of accounts (CPT-05).
class _AccountMenu extends ConsumerWidget {
  const _AccountMenu({required this.account});

  final AccountRow? account;

  static String _kind(BuildContext context, AccountRow a) =>
      a.kind == AccountKind.xtream.index ? 'Xtream' : 'M3U';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = account;
    if (a == null) return const SizedBox.shrink();
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final expired = a.expiresAt?.isBefore(DateTime.now()) ?? false;
    final ok = !expired && a.lastSyncError == null;
    return MenuAnchor(
      menuChildren: [
        for (final other in accounts)
          MenuItemButton(
            leadingIcon: Icon(other.id == a.id ? Icons.check : Icons.cloud_outlined),
            onPressed: other.id == a.id ? null : () => setActiveAccount(ref, other.id),
            child: Text(other.name),
          ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.add),
          onPressed: () => Navigator.of(context, rootNavigator: true)
              .push(MaterialPageRoute<void>(builder: (_) => const AddAccountScreen())),
          child: Text(l.addAccount),
        ),
      ],
      builder: (_, menu, _) => Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
            child: Row(children: [
              Badge(
                smallSize: 10,
                alignment: Alignment.bottomRight,
                backgroundColor: ok ? const Color(0xFF3CCB7F) : scheme.error,
                child: Icon(Icons.cloud, size: 24, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                  Text(
                    expired ? l.accountExpired : _kind(context, a),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ]),
              ),
              Icon(Icons.expand_more, size: 20, color: scheme.onSurfaceVariant),
            ]),
          ),
        ),
      ),
    );
  }
}
