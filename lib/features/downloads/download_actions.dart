import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/content_service.dart';
import '../../data/db/database.dart';
import '../../data/downloads/download_service.dart';
import '../../data/kinds.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/focus.dart';
import '../../ui/widgets.dart';
import '../player/mobile_data.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';

DownloadStatus statusOf(DownloadRow d) => DownloadStatus.values[d.status];

IconData downloadIcon(DownloadRow? d) => switch (d == null ? null : statusOf(d)) {
  null => Icons.download_rounded,
  DownloadStatus.queued => Icons.schedule_rounded,
  DownloadStatus.running => Icons.downloading_rounded,
  DownloadStatus.paused => Icons.pause_circle_outline_rounded,
  DownloadStatus.done => Icons.download_done_rounded,
  DownloadStatus.failed => Icons.error_outline_rounded,
};

/// "1,4 Go", in the units people read on their devices.
String formatBytes(AppLocalizations l, int bytes) {
  if (bytes >= 1000 * 1000 * 1000) return l.sizeGb(bytes / 1e9);
  return l.sizeMb((bytes / 1e6).round());
}

String downloadLabel(AppLocalizations l, DownloadRow d, DownloadProgress? now, {bool held = false}) {
  final running = now?.id == d.id ? now : null;
  return switch (statusOf(d)) {
    DownloadStatus.queued => held ? l.downloadHeld : l.downloadQueued,
    DownloadStatus.running =>
      running?.fraction == null ? l.downloadRunning : l.downloadPercent((running!.fraction! * 100).floor()),
    DownloadStatus.paused => l.downloadPaused,
    DownloadStatus.done => l.downloadDone,
    DownloadStatus.failed => switch (DownloadError.values.asNameMap()[d.error]) {
      DownloadError.accessDenied => l.downloadRefused,
      DownloadError.tooManyConnections => l.errorTooManyConnections,
      DownloadError.noSpace => l.downloadNoSpace,
      DownloadError.notAFile => l.downloadNotAFile,
      DownloadError.missing => l.downloadMissing,
      DownloadError.network || null => l.downloadCut,
    },
  };
}

/// Reminds once what may be downloaded, then warns about mobile data (REG-04)
/// and adds to the queue (TEL-01).
Future<void> _start(BuildContext context, WidgetRef ref, Future<void> Function(DownloadService) add) async {
  final l = context.l10n;
  final (db, downloads) = (ref.read(databaseProvider), ref.read(downloadServiceProvider));
  if (await db.setting('downloadNotice') == null) {
    if (!context.mounted) return;
    if (!await confirmDialog(context, message: l.downloadNotice, confirmLabel: l.download)) return;
    await db.setSetting('downloadNotice', 'seen');
  }
  if (!context.mounted || !await confirmMobileData(context)) return;
  await add(downloads);
  if (context.mounted) showMessage(context, l.downloadAdded);
}

Future<void> downloadMovie(BuildContext context, WidgetRef ref, AccountRow account, MovieRow movie) =>
    _start(context, ref, (s) => s.addMovie(account, movie));

Future<void> downloadEpisode(BuildContext context, WidgetRef ref, AccountRow account, SeriesRow series, EpisodeItem e) =>
    _start(context, ref, (s) => s.addEpisode(account, series, e));

/// What can be done with a download, for menus (TEL-02).
List<Widget> downloadTiles(BuildContext context, WidgetRef ref, DownloadRow d, {bool autofocus = false}) {
  final l = context.l10n;
  final service = ref.read(downloadServiceProvider);
  final status = statusOf(d);
  void then(Future<void> Function() action) {
    Navigator.pop(context);
    unawaited(action());
  }

  return [
    if (status == DownloadStatus.queued || status == DownloadStatus.running)
      ListTile(
        autofocus: autofocus,
        leading: const Icon(Icons.pause_rounded),
        title: Text(l.downloadPause),
        onTap: () => then(() => service.pause(d.id)),
      )
    else if (status != DownloadStatus.done)
      ListTile(
        autofocus: autofocus,
        leading: Icon(status == DownloadStatus.failed ? Icons.refresh_rounded : Icons.play_arrow_rounded),
        title: Text(status == DownloadStatus.failed ? l.retry : l.downloadResume),
        onTap: () => then(() => service.resume(d.id)),
      ),
    ListTile(
      autofocus: autofocus && status == DownloadStatus.done,
      leading: Icon(status == DownloadStatus.done ? Icons.delete_outline_rounded : Icons.close_rounded),
      title: Text(status == DownloadStatus.done ? l.downloadDelete : l.downloadCancel),
      onTap: () => then(() => service.remove(d)),
    ),
  ];
}

Future<void> showDownloadSheet(BuildContext context, DownloadRow d) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 640),
  builder: (_) => Consumer(
    builder: (c, ref, _) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(splitDisplayName(d.title).title, maxLines: 2, overflow: TextOverflow.ellipsis)),
          ...downloadTiles(c, ref, d, autofocus: true),
        ],
      ),
    ),
  ),
);

/// On the page of a film: downloads it, then shows where it stands.
class MovieDownloadButton extends ConsumerWidget {
  const MovieDownloadButton({super.key, required this.account, required this.movie});

  final AccountRow account;
  final MovieRow movie;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final d = ref.watch(downloadOfProvider((accountId: account.id, kind: ContentKind.movie, key: movie.externalId)));
    final now = ref.watch(downloadProgressProvider).value;
    return TvButton(
      label: d == null ? l.download : downloadLabel(l, d, now),
      icon: downloadIcon(d),
      onPressed: () => d == null ? downloadMovie(context, ref, account, movie) : showDownloadSheet(context, d),
    );
  }
}

/// Plays a finished download, without the network (TEL-03). The episodes that
/// follow are those of the same series on the device.
Future<void> playDownload(BuildContext context, WidgetRef ref, AccountRow account, DownloadRow d) async {
  final db = ref.read(databaseProvider);
  final kind = ContentKind.values[d.kind];
  final progress = await db.progressFor(ref.read(activeProfileIdProvider), account.id, kind, d.stableKey);
  final start = progress != null && !progress.watched && progress.positionMs > 0
      ? Duration(milliseconds: progress.positionMs)
      : null;
  final PlayRequest request;
  if (kind == ContentKind.movie) {
    // The provider may have removed it from the catalog since.
    final movie = await db.movieByKey(account.id, d.stableKey) ??
        MovieRow(
          id: -d.id,
          accountId: account.id,
          externalId: d.stableKey,
          title: d.title,
          searchName: '',
          categoryId: d.categoryId,
          poster: d.image,
          extension: d.extension,
          sortOrder: 0,
        );
    request = MoviePlayRequest(account, movie: movie, start: start);
  } else {
    final series = await db.seriesByKey(account.id, d.seriesKey!) ??
        SeriesRow(
          id: -d.id,
          accountId: account.id,
          externalId: d.seriesKey!,
          title: d.seriesTitle ?? d.title,
          searchName: '',
          categoryId: d.categoryId,
          poster: d.image,
          sortOrder: 0,
        );
    final rows = [
      for (final o in await db.allDownloads())
        if (o.accountId == account.id && o.seriesKey == d.seriesKey && statusOf(o) == DownloadStatus.done) o,
    ]..sort((a, b) => (a.season ?? 0) != (b.season ?? 0)
        ? (a.season ?? 0).compareTo(b.season ?? 0)
        : (a.episode ?? 0).compareTo(b.episode ?? 0));
    final index = rows.indexWhere((o) => o.id == d.id);
    if (index < 0) return;
    request = EpisodePlayRequest(
      account,
      series: series,
      index: index,
      start: start,
      episodes: [
        for (final o in rows)
          EpisodeItem(
            key: o.stableKey,
            season: o.season ?? 1,
            number: o.episode ?? 1,
            title: o.title,
            extension: o.extension,
            image: o.image,
          ),
      ],
    );
  }
  if (context.mounted) await openPlayer(context, request);
}
