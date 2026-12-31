import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/kinds.dart';
import '../../platform/platform_bridge.dart';
import '../../ui/widgets.dart';
import 'play_request.dart';

/// Accepted once, until the app closes.
final _acceptedProvider = NotifierProvider<_Accepted, bool>(_Accepted.new);

class _Accepted extends Notifier<bool> {
  @override
  bool build() => false;

  void accept() => state = true;
}

/// Warns before using mobile data (REG-04). [request] is what will be played,
/// null for a download. Returns whether to go on.
Future<bool> confirmMobileData(BuildContext context, {PlayRequest? request}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(_acceptedProvider) || !await PlatformBridge.onMobileData()) return true;
  if (await container.read(databaseProvider).setting('warnMobileData') == 'false') return true;
  if (request != null && await _isDownloaded(container, request)) return true;
  if (!context.mounted) return false;
  final l = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.signal_cellular_alt_rounded),
      content: Text(l.mobileDataWarning),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
        FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, true), child: Text(l.continueAnyway)),
      ],
    ),
  );
  if (ok ?? false) container.read(_acceptedProvider.notifier).accept();
  return ok ?? false;
}

Future<bool> _isDownloaded(ProviderContainer container, PlayRequest r) async {
  final downloads = container.read(downloadServiceProvider);
  return switch (r) {
    LivePlayRequest() => false,
    MoviePlayRequest(:final movie) =>
      await downloads.localFile(r.account.id, ContentKind.movie, movie.externalId) != null,
    EpisodePlayRequest(:final episode) =>
      await downloads.localFile(r.account.id, ContentKind.episode, episode.key) != null,
  };
}
