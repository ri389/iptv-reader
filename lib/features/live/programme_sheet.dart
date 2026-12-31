import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';

/// The coming hours of a channel.
final scheduleProvider = FutureProvider.autoDispose
    .family<List<Programme>, ({AccountRow account, ChannelRow channel})>(
        (ref, arg) => ref.watch(contentServiceProvider).schedule(arg.account, arg.channel));

/// Sets a reminder at the start of [p], or removes it (EPG-08).
Future<void> toggleReminder(BuildContext context, WidgetRef ref, ChannelRow channel, Programme p) async {
  final l = context.l10n;
  final r = await ref.read(reminderServiceProvider).toggle(ref.read(activeProfileIdProvider), channel, p);
  if (!context.mounted) return;
  showMessage(context, !r.added ? l.reminderRemoved : (r.notified ? l.reminderAdded : l.reminderNoNotification));
}

/// Programme details: times, duration, summary (EPG-05), with what comes next.
Future<void> showProgrammeSheet(
  BuildContext context, {
  required AccountRow account,
  required ChannelRow channel,
  required List<Programme> programmes,
}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ProgrammeSheet(account: account, channel: channel, programmes: programmes),
    );

class _ProgrammeSheet extends ConsumerWidget {
  const _ProgrammeSheet({required this.account, required this.channel, required this.programmes});

  final AccountRow account;
  final ChannelRow channel;

  /// Those already known, shown until the whole schedule arrives.
  final List<Programme> programmes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final now = DateTime.now();
    final schedule = ref.watch(scheduleProvider((account: account, channel: channel))).value ?? const [];
    final upcoming = (schedule.isEmpty ? programmes : schedule).where((p) => p.end.isAfter(now)).toList();
    final reminders = ref.watch(reminderKeysProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: upcoming.isEmpty
            ? Padding(padding: const EdgeInsets.all(32), child: Text(l.noEpg, textAlign: TextAlign.center))
            : ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                itemCount: upcoming.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(splitDisplayName(channel.name).title, style: theme.textTheme.titleMedium),
                    );
                  }
                  final p = upcoming[i - 1];
                  final future = p.start.isAfter(now);
                  final reminded = reminders.contains(reminderKey(channel.accountId, channel.externalId, p.start));
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FocusCard(
                      autofocus: i == 1,
                      scale: 1.01,
                      onPressed: () {
                        if (future) toggleReminder(context, ref, channel, p);
                      },
                      semanticLabel: future ? '${p.title}, ${reminded ? l.reminderRemove : l.reminderSet}' : p.title,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        color: theme.colorScheme.surfaceContainerHigh,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text(
                                  '${p.isOnAt(now) ? '${l.liveBadge} · ' : ''}'
                                  '${formatTimeOfDay(context, p.start)} – ${formatTimeOfDay(context, p.end)}'
                                  '  ·  ${l.durationMinutes(p.end.difference(p.start).inMinutes)}',
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                              if (future) ReminderIcon(reminded: reminded),
                            ]),
                            const SizedBox(height: 4),
                            Text(p.title, style: theme.textTheme.titleLarge),
                            if (p.isOnAt(now)) ...[
                              const SizedBox(height: 8),
                              LinearProgressIndicator(value: p.progressAt(now)),
                            ],
                            if (p.description != null && p.description!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(p.description!, style: theme.textTheme.bodyMedium),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class ReminderIcon extends StatelessWidget {
  const ReminderIcon({super.key, required this.reminded});

  final bool reminded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Icon(
      reminded ? Icons.notifications_active_rounded : Icons.notification_add_outlined,
      size: 20,
      color: reminded ? scheme.primary : scheme.onSurfaceVariant,
    );
  }
}
