import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import 'multi_view_screen.dart';
import 'phone_orientation.dart';
import 'pip_screen.dart';
import 'play_request.dart';
import 'player_screen.dart';
import 'player_session.dart';

/// The player inside a page: the rest of the page stays usable below or next
/// to it. Closes when its section is left, so that only one stream is ever
/// open (LEC-21).
class InlinePlayer extends ConsumerStatefulWidget {
  const InlinePlayer({
    super.key,
    required this.request,
    required this.onRequest,
    required this.onClose,
    this.card = true,
  });

  final PlayRequest request;

  /// The player moved on by itself: next episode, other channel.
  final ValueChanged<PlayRequest> onRequest;
  final VoidCallback onClose;

  /// Framed with a header above (wide screens), or edge to edge with the
  /// title below (phones).
  final bool card;

  @override
  ConsumerState<InlinePlayer> createState() => InlinePlayerState();
}

class InlinePlayerState extends ConsumerState<InlinePlayer> {
  late final PlayerSession _session = createSession(ref, widget.request);
  late final PlayerSlot _slot = ref.read(playerSlotProvider);
  bool _full = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
    _slot.close = _close;
    unawaited(_session.start());
  }

  bool _phone = false;
  bool _upright = true;

  /// Turning the phone on its side enlarges the video.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _phone = PhoneOrientation.isPhone(context, tv: ref.read(isTvProvider));
    final upright = MediaQuery.orientationOf(context) == Orientation.portrait;
    if (_phone && !upright && _upright) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(goFullscreen());
      });
    }
    _upright = upright;
  }

  @override
  void didUpdateWidget(InlinePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.request, oldWidget.request) && !identical(widget.request, _session.request)) {
      // After the frame: the session notifies its listeners at once.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_session.switchTo(widget.request));
      });
    }
  }

  @override
  void dispose() {
    if (_slot.close == _close) _slot.close = null;
    if (_phone) PhoneOrientation.release();
    _session
      ..removeListener(_onSession)
      ..dispose();
    super.dispose();
  }

  void _close() {
    if (mounted) widget.onClose();
  }

  PlayRequest? _reported;

  void _onSession() {
    final r = _session.request;
    if (!mounted || identical(r, widget.request) || identical(r, _reported)) return;
    _reported = r;
    widget.onRequest(r);
  }

  Future<void> goFullscreen() => _above(() => openFullscreen(context, _session));

  Future<void> _openPip() async {
    var close = false;
    await _above(() async => close = await openPip(context, _session));
    if (close) _close();
  }

  /// The video leaves the page while a screen opened above shows it.
  Future<void> _above(Future<void> Function() open) async {
    if (_full) return;
    setState(() => _full = true);
    await open();
    if (mounted) setState(() => _full = false);
  }

  (String, String?) _titles(AppLocalizations l) => switch (_session.request) {
    LivePlayRequest(:final channels, :final index) => (
      splitDisplayName(channels[index].name).title,
      _session.currentProgramme?.title,
    ),
    MoviePlayRequest(:final movie) => (splitDisplayName(movie.title).title, null),
    final EpisodePlayRequest r => (
      splitDisplayName(r.series.title).title,
      l.episodeCode(r.episode.season, r.episode.number),
    ),
  };

  @override
  Widget build(BuildContext context) => PopScope(
    // On phones the page sits above the shell, which then never sees "back".
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: _build(context),
  );

  Widget _build(BuildContext context) {
    ref.listen(visibleTabProvider, (_, _) => widget.onClose());
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final video = LayoutBuilder(
      builder: (context, c) {
        final screen = MediaQuery.sizeOf(context).height;
        // Low enough for the first episodes to stay in sight below.
        return SizedBox(
          width: c.maxWidth,
          height: min(c.maxWidth * 9 / 16, screen * (widget.card ? 0.55 : 0.45)),
          child: ColoredBox(
            color: Colors.black,
            child: _full
                ? null
                : PlayerSurface(
                    session: _session,
                    embedded: true,
                    fullscreen: false,
                    onToggleFullscreen: goFullscreen,
                    onPip: _openPip,
                    onMultiView: () => _above(() => openMultiView(context, _session, fromPage: true)),
                    onClose: widget.onClose,
                  ),
          ),
        );
      },
    );

    final heading = ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        final (title, detail) = _titles(l);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.nowPlaying, style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(
                text: title,
                children: [
                  if (detail != null)
                    TextSpan(
                      text: '  ·  $detail',
                      style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: widget.card ? theme.textTheme.titleLarge : theme.textTheme.titleMedium,
            ),
          ],
        );
      },
    );

    if (!widget.card) {
      return Material(
        color: scheme.surfaceContainerLow,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            video,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(child: heading),
                  IconButton(tooltip: l.closePlayer, icon: const Icon(Icons.close), onPressed: widget.onClose),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: 12),
              LayoutBuilder(
                builder: (context, _) => MediaQuery.sizeOf(context).width < 1200
                    ? IconButton.filledTonal(
                        tooltip: l.closePlayer,
                        icon: const Icon(Icons.close),
                        onPressed: widget.onClose,
                      )
                    : OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 46)),
                        icon: const Icon(Icons.close, size: 20),
                        label: Text(l.closePlayer),
                        onPressed: widget.onClose,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(16), child: video),
        ],
      ),
    );
  }
}
