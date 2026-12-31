import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';

/// Shown while an account has no catalog yet: it is on its way, or it could
/// not be downloaded.
class CatalogEmpty extends ConsumerWidget {
  const CatalogEmpty({super.key, required this.account, required this.icon});

  final AccountRow account;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final sync = ref.watch(syncProgressProvider(account.id)).value;
    final failed = account.lastSyncError != null && (sync == null || sync.done);
    if (!failed) return EmptyState(message: l.catalogLoading, icon: icon);
    return EmptyState(
      message: '${l.catalogFailed}\n${failureKindMessage(l, account.lastSyncError)}',
      icon: Icons.cloud_off_rounded,
      action: TvButton(
        label: l.retry,
        icon: Icons.refresh_rounded,
        onPressed: () => unawaited(ref.read(syncServiceProvider).sync(account.id)),
      ),
    );
  }
}
