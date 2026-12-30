import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../ui/widgets.dart';
import '../accounts/add_account_screen.dart';

/// Back, current account and search, above every section on wide screens.
class TopBar extends ConsumerStatefulWidget {
  const TopBar({
    super.key,
    required this.account,
    required this.controller,
    required this.focusNode,
    required this.scopeLabel,
    required this.onRemoveScope,
    required this.onQuery,
    required this.onClear,
    required this.onBack,
  });

  final AccountRow? account;
  final TextEditingController controller;
  final FocusNode focusNode;

  /// Section the search is limited to; null when it covers everything.
  final String? scopeLabel;
  final VoidCallback onRemoveScope;
  final ValueChanged<String> onQuery;
  final VoidCallback onClear;
  final VoidCallback onBack;

  @override
  ConsumerState<TopBar> createState() => _TopBarState();
}

class _TopBarState extends ConsumerState<TopBar> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) widget.onQuery(text);
    });
  }

  void _clear() {
    _debounce?.cancel();
    widget.onClear();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final account = widget.account;
    final tv = ref.watch(isTvProvider);
    final compact = MediaQuery.sizeOf(context).width < 1100;
    final sync = account == null ? null : ref.watch(syncProgressProvider(account.id)).value;
    final syncing = sync != null && !sync.done;

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 16, 10),
      child: Row(children: [
        IconButton(
          tooltip: l.back,
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: widget.onBack,
        ),
        const SizedBox(width: 8),
        SizedBox(width: compact ? 200 : 280, child: _AccountMenu(account: account)),
        const SizedBox(width: 14),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: CallbackShortcuts(
                bindings: {const SingleActivator(LogicalKeyboardKey.escape): _clear},
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) => TextField(
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    onChanged: _onChanged,
                    onSubmitted: widget.onQuery,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      hintText: l.searchHint,
                      prefixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Icon(Icons.search, size: 22),
                        ),
                        if (widget.scopeLabel != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: InputChip(
                              label: Text(widget.scopeLabel!),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              onDeleted: widget.onRemoveScope,
                              deleteIcon: const Icon(Icons.close, size: 16),
                              deleteButtonTooltipMessage: l.everywhere,
                            ),
                          ),
                      ]),
                      suffixIcon: widget.controller.text.isNotEmpty
                          ? IconButton(tooltip: l.close, icon: const Icon(Icons.close, size: 20), onPressed: _clear)
                          : tv
                              ? null
                              : Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(color: scheme.outlineVariant),
                                    ),
                                    child: Text('Ctrl+K', style: theme.textTheme.labelMedium),
                                  ),
                                ),
                      suffixIconConstraints: const BoxConstraints(minHeight: 40),
                    ),
                  ),
                ),
              ),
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
      ]),
    );
  }
}

/// Current account with its state; opens the list of accounts (CPT-05).
class _AccountMenu extends ConsumerWidget {
  const _AccountMenu({required this.account});

  final AccountRow? account;

  static String _kind(BuildContext context, AccountRow a) =>
      a.kind == AccountKind.xtream.index ? 'Xtream' : context.l10n.tabM3u;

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
