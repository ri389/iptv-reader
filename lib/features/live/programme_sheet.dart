import 'package:material_ui/material_ui.dart';

import '../../data/catalog/content_service.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';

/// Programme details: times, duration, summary (EPG-05), with what comes next.
Future<void> showProgrammeSheet(BuildContext context, {required String channelName, required List<Programme> programmes}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) {
      final l = c.l10n;
      final theme = Theme.of(c);
      final now = DateTime.now();
      final upcoming = programmes.where((p) => p.end.isAfter(now)).take(4).toList();
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.8),
          child: upcoming.isEmpty
              ? Padding(padding: const EdgeInsets.all(32), child: Text(l.noEpg, textAlign: TextAlign.center))
              : ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  children: [
                    Text(channelName, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    for (final (i, p) in upcoming.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FocusCard(
                          autofocus: i == 0,
                          scale: 1.01,
                          onPressed: () {},
                          semanticLabel: p.title,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            color: theme.colorScheme.surfaceContainerHigh,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${p.isOnAt(now) ? '${l.liveBadge} · ' : ''}'
                                  '${formatTimeOfDay(c, p.start)} – ${formatTimeOfDay(c, p.end)}'
                                  '  ·  ${l.durationMinutes(p.end.difference(p.start).inMinutes)}',
                                  style: theme.textTheme.labelLarge,
                                ),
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
                      ),
                  ],
                ),
        ),
      );
    },
  );
}
