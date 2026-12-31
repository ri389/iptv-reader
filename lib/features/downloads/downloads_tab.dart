import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/downloads/download_service.dart';
import '../../data/kinds.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import 'download_actions.dart';

/// Looked at again whenever a download ends or is deleted.
final _spaceProvider = FutureProvider.autoDispose<int?>((ref) {
  ref.watch(downloadsProvider.select(
      (d) => d.value?.fold<int>(0, (total, r) => total + (r.status == DownloadStatus.done.index ? r.receivedBytes : 0))));
  return ref.watch(downloadServiceProvider).spaceLeft();
});

/// Films and episodes of the account kept on the device: queue, space left,
/// offline playback (TEL-02, TEL-03).
class DownloadsTab extends ConsumerWidget {
  const DownloadsTab({super.key, required this.account});

  final AccountRow account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final movies = ref.watch(excludedCategoriesProvider((accountId: account.id, kind: ContentKind.movie)));
    final series = ref.watch(excludedCategoriesProvider((accountId: account.id, kind: ContentKind.series)));
    final rows = [
      if (movies != null && series != null)
        for (final d in ref.watch(downloadsProvider).value ?? const <DownloadRow>[])
          // PAR-03: a locked film stays locked once downloaded.
          if (d.accountId == account.id &&
              !(d.kind == ContentKind.movie.index ? movies : series).contains(d.categoryId))
            d,
    ];
    if (rows.isEmpty) return EmptyState(message: l.emptyDownloads, icon: Icons.download_rounded);
    final now = ref.watch(downloadProgressProvider).value;
    final held = ref.read(downloadServiceProvider).heldByPlayer;
    final free = ref.watch(_spaceProvider).value;
    final used = rows.fold<int>(0, (total, d) => total + d.receivedBytes);

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pageGutter(context), 14, pageGutter(context), 6),
          child: Row(
            children: [
              Icon(Icons.storage_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  free == null
                      ? l.downloadUsed(formatBytes(l, used))
                      : l.downloadSpace(formatBytes(l, used), formatBytes(l, free)),
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (c, i) => Padding(
              padding: EdgeInsets.symmetric(horizontal: pageGutter(context), vertical: 4),
              child: _DownloadCard(
                key: ValueKey(rows[i].id),
                account: account,
                row: rows[i],
                now: now?.id == rows[i].id ? now : null,
                held: held,
                autofocus: i == 0,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DownloadCard extends ConsumerWidget {
  const _DownloadCard({
    super.key,
    required this.account,
    required this.row,
    required this.now,
    required this.held,
    required this.autofocus,
  });

  final AccountRow account;
  final DownloadRow row;
  final DownloadProgress? now;
  final bool held;
  final bool autofocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final d = row;
    final status = statusOf(d);
    final done = status == DownloadStatus.done;
    final service = ref.read(downloadServiceProvider);
    final (received, total) = (now?.received ?? d.receivedBytes, now?.total ?? d.totalBytes);
    final title = d.seriesTitle == null
        ? splitDisplayName(d.title).title
        : '${splitDisplayName(d.seriesTitle!).title} · ${l.episodeCode(d.season ?? 1, d.episode ?? 1)}';
    final size = switch ((received, total)) {
      (0, null) => null,
      (_, final int t) when !done => '${formatBytes(l, received)} / ${formatBytes(l, t)}',
      _ => formatBytes(l, received),
    };
    return FocusCard(
      scale: 1.02,
      autofocus: autofocus,
      onPressed: () => done ? playDownload(context, ref, account, d) : showDownloadSheet(context, d),
      onLongPress: () => showDownloadSheet(context, d),
      semanticLabel: title,
      child: Container(
        color: scheme.surfaceContainer,
        padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetImage(
                d.image,
                width: 60,
                height: 80,
                placeholderIcon: d.kind == ContentKind.movie.index ? Icons.movie_outlined : Icons.video_library,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    [downloadLabel(l, d, now, held: held), ?size].join('  ·  '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: status == DownloadStatus.failed ? scheme.error : scheme.onSurfaceVariant,
                        ),
                  ),
                  if (!done && status != DownloadStatus.failed) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: total == null || total <= 0
                          ? (status == DownloadStatus.running ? null : 0)
                          : received / total,
                    ),
                  ],
                ],
              ),
            ),
            // For touch and mouse; the remote opens the same choices with OK.
            ExcludeFocus(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (status == DownloadStatus.queued || status == DownloadStatus.running)
                  IconButton(
                    tooltip: l.downloadPause,
                    icon: const Icon(Icons.pause_rounded),
                    onPressed: () => service.pause(d.id),
                  )
                else if (!done)
                  IconButton(
                    tooltip: status == DownloadStatus.failed ? l.retry : l.downloadResume,
                    icon: Icon(status == DownloadStatus.failed ? Icons.refresh_rounded : Icons.play_arrow_rounded),
                    onPressed: () => service.resume(d.id),
                  ),
                IconButton(
                  tooltip: done ? l.downloadDelete : l.downloadCancel,
                  icon: Icon(done ? Icons.delete_outline_rounded : Icons.close_rounded),
                  onPressed: () async {
                    if (!done || await confirmDialog(context, message: l.downloadDeleteConfirm(title), confirmLabel: l.delete)) {
                      await service.remove(d);
                    }
                  },
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
