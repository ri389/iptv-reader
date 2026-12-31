import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../ui/focus.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';
import 'channel_picker.dart';
import 'multi_layout.dart';
import 'phone_orientation.dart';
import 'play_request.dart';
import 'player_screen.dart';
import 'player_session.dart';

/// Up to four videos at once, starting with the one of [session], which keeps
/// playing on the way in and back (LEC-20). [fromPage]: opened from a player
/// inside a page, not already on the whole screen.
Future<void> openMultiView(BuildContext context, PlayerSession session, {required bool fromPage}) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => MultiViewScreen(session: session, fromPage: fromPage),
        transitionDuration: const Duration(milliseconds: 150),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );

class _Tile {
  _Tile(this.session);

  final PlayerSession session;
  final key = GlobalKey();
  final focus = FocusNode(debugLabel: 'screen');
}

class MultiViewScreen extends ConsumerStatefulWidget {
  const MultiViewScreen({super.key, required this.session, required this.fromPage});

  final PlayerSession session;
  final bool fromPage;

  @override
  ConsumerState<MultiViewScreen> createState() => _MultiViewScreenState();
}

class _MultiViewScreenState extends ConsumerState<MultiViewScreen> {
  late final List<_Tile> _tiles = [_Tile(widget.session)];

  /// The one that is heard.
  late _Tile _active = _tiles.first;

  /// The active one takes the whole screen; the others go on playing.
  bool _large = false;
  bool _controls = true;
  bool _picking = false;
  Timer? _hideTimer;
  bool? _phone;
  late final double _volume;

  @override
  void initState() {
    super.initState();
    final volume = widget.session.player.state.volume;
    _volume = volume > 0 ? volume : 100;
    if (Platform.isAndroid) SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (Platform.isWindows && widget.fromPage) unawaited(defaultEnterNativeFullscreen());
    _applySound();
    // There is no pause here: a video left paused would have no way out.
    if (widget.session.error == null) unawaited(widget.session.player.play());
    _showControls();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phone != null) return;
    _phone = PhoneOrientation.isPhone(context, tv: ref.read(isTvProvider));
    if (_phone!) PhoneOrientation.landscape();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    if (widget.fromPage) {
      if (Platform.isWindows) unawaited(defaultExitNativeFullscreen());
      if (Platform.isAndroid) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      // The page stays upright until its player closes.
      if (_phone ?? false) PhoneOrientation.portrait();
    }
    for (final t in _tiles) {
      t.focus.dispose();
    }
    unawaited(_handBack(widget.session, [for (final t in _tiles) t.session], _active.session.request, _volume));
    super.dispose();
  }

  /// Leaves one stream only: that of the player this screen was opened from.
  static Future<void> _handBack(PlayerSession main, List<PlayerSession> open, PlayRequest heard, double volume) async {
    final others = open.where((s) => s != main).toList();
    // Closed first: the account may not allow one more stream (LEC-21).
    await Future.wait([for (final s in others) s.close()]);
    for (final s in others) {
      s.dispose();
    }
    if (main.closed) return;
    await main.player.setVolume(volume);
    await main.takeSound();
    if (open.contains(main)) return;
    await (main.isLive && heard is LivePlayRequest ? main.switchTo(heard) : main.retry());
  }

  // ---- screens ----------------------------------------------------------------------------

  void _applySound() {
    for (final t in _tiles) {
      unawaited(t.session.player.setVolume(t == _active ? _volume : 0));
    }
    unawaited(_active.session.takeSound());
  }

  void _listen(_Tile t) {
    if (_active == t) return;
    setState(() => _active = t);
    _applySound();
  }

  int _used(int accountId, {_Tile? except}) =>
      _tiles.where((t) => t != except && t.session.request.account.id == accountId).length;

  List<AccountRow> get _accounts => ref.read(accountsProvider).value ?? const [];

  /// One more stream of [a] would pass what its provider announces, not
  /// counting [replaced], which gives its place.
  bool _beyond(AccountRow a, {_Tile? replaced}) =>
      freeConnections(a.maxConnections, _used(a.id, except: replaced)) == 0;

  /// The provider decides in the end, so this warns and lets the user try.
  Future<bool> _acceptsBeyond(AccountRow a) async {
    final l = context.l10n;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(l.multiLimit(a.maxConnections ?? 1)),
        ),
        actions: [
          TextButton(autofocus: true, onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.tryAnyway)),
        ],
      ),
    );
    return yes ?? false;
  }

  Future<LivePlayRequest?> _pick(_Tile near) async {
    final accounts = _accounts;
    if (accounts.isEmpty) return null;
    _hideTimer?.cancel();
    _picking = true;
    final request = near.session.request;
    final picked = await pickChannel(
      context,
      accounts: accounts,
      account: accounts.where((a) => a.id == request.account.id).firstOrNull ?? accounts.first,
      categoryId: near.session.channel?.categoryId,
    );
    _picking = false;
    if (!mounted) return null;
    _showControls();
    return picked == null ? null : _light(picked);
  }

  /// Several videos share the connection, and a phone shows them small: the
  /// lighter quality is enough there.
  Future<LivePlayRequest> _light(LivePlayRequest r) async {
    if (!(_phone ?? false) && !(ref.read(dataSaverProvider).value ?? false)) return r;
    final ch = r.channels[r.index];
    final light = lighterVariant(ch, await ref.read(databaseProvider).channelVariants(ch.accountId, ch.variantKey));
    if (light == null) return r;
    return LivePlayRequest(r.account, channels: [...r.channels]..[r.index] = light, index: r.index);
  }

  /// [warned]: the limit was written next to the button.
  Future<void> _add({bool warned = false}) async {
    if (_tiles.length >= maxScreens || _picking) return;
    final request = await _pick(_active);
    if (request == null || !mounted) return;
    final beyond = _beyond(request.account);
    if (beyond && !warned && !await _acceptsBeyond(request.account)) return;
    if (!mounted) return;
    final tile = _Tile(createSession(ref, request, secondary: true)..beyondLimit = beyond);
    // Silent from the start; the sound stays where it is.
    unawaited(tile.session.player.setVolume(0));
    unawaited(tile.session.start());
    setState(() {
      _tiles.add(tile);
      _large = false;
    });
  }

  Future<void> _change(_Tile t) async {
    if (_picking) return;
    final request = await _pick(t);
    if (request == null || !mounted || !_tiles.contains(t)) return;
    final beyond = _beyond(request.account, replaced: t);
    // Same account, same number of streams: already accepted.
    final sameAccount = request.account.id == t.session.request.account.id;
    if (beyond && !sameAccount && !await _acceptsBeyond(request.account)) return;
    if (!mounted || !_tiles.contains(t)) return;
    if (t.session == widget.session && !t.session.isLive) {
      // A film goes back to its page afterwards: it keeps its own player.
      final tile = _Tile(createSession(ref, request, secondary: true)..beyondLimit = beyond);
      await t.session.suspend();
      if (!mounted) return tile.session.dispose();
      setState(() {
        _tiles[_tiles.indexOf(t)] = tile;
        if (_active == t) _active = tile;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => t.focus.dispose());
      _applySound();
      unawaited(tile.session.start());
    } else {
      if (t.session != widget.session) t.session.beyondLimit = beyond;
      unawaited(t.session.switchTo(request));
    }
  }

  /// The last screen left goes back to the ordinary player.
  Future<void> _remove(_Tile t) async {
    if (_tiles.length == 1) return Navigator.of(context).pop();
    setState(() {
      _tiles.remove(t);
      _large = false;
      if (_active == t) _active = _tiles.first;
    });
    _applySound();
    _active.focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => t.focus.dispose());
    if (t.session == widget.session) {
      await t.session.suspend();
    } else {
      t.session.dispose();
    }
  }

  void _toggleLarge(_Tile t) {
    if (_tiles.length == 1) return Navigator.of(context).pop();
    _listen(t);
    setState(() => _large = !_large);
    _showControls();
  }

  // ---- controls ---------------------------------------------------------------------------

  void _showControls() {
    _hideTimer?.cancel();
    if (!_controls) setState(() => _controls = true);
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controls = false);
    });
  }

  void _onTap(_Tile t) {
    if (_active == t && _controls && !Platform.isWindows) {
      _hideTimer?.cancel();
      setState(() => _controls = false);
      return;
    }
    t.focus.requestFocus();
    _listen(t);
    _showControls();
  }

  KeyEventResult _onKey(_Tile t, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (isSelectKey(k)) {
      unawaited(_openMenu(t));
    } else if (k == LogicalKeyboardKey.keyF) {
      _toggleLarge(t);
    } else if (k == LogicalKeyboardKey.escape) {
      unawaited(Navigator.of(context).maybePop());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Everything the buttons do, for remotes and keyboards.
  Future<void> _openMenu(_Tile t) async {
    final l = context.l10n;
    final action = await showDialog<VoidCallback>(
      context: context,
      builder: (c) {
        Widget item(IconData icon, String label, VoidCallback run, {bool autofocus = false}) => ListTile(
          autofocus: autofocus,
          leading: Icon(icon),
          title: Text(label),
          onTap: () => Navigator.pop(c, run),
        );
        return SimpleDialog(
          title: Text(splitDisplayName(t.session.title).title),
          children: [
            if (_tiles.length < maxScreens) item(Icons.add_rounded, l.addChannel, _add, autofocus: true),
            item(Icons.swap_horiz_rounded, l.changeChannel, () => _change(t), autofocus: _tiles.length >= maxScreens),
            if (_tiles.length > 1) ...[
              item(
                _large ? Icons.grid_view_rounded : Icons.open_in_full_rounded,
                _large ? l.showAllScreens : l.enlarge,
                () => _toggleLarge(t),
              ),
              item(Icons.close_rounded, l.removeScreen, () => _remove(t)),
            ],
          ],
        );
      },
    );
    if (mounted) action?.call();
  }

  // ---- build ------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    // Kept up to date for the limits read on demand.
    final accounts = ref.watch(accountsProvider).value ?? const <AccountRow>[];
    final alone = _tiles.length == 1;
    final note = accounts.isNotEmpty && accounts.every(_beyond)
        ? l.multiLimit(_active.session.request.account.maxConnections ?? 1)
        : null;
    return PopScope(
      canPop: !_large,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _large = false);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // The videos keep their size behind the keyboard of the channel search.
        resizeToAvoidBottomInset: false,
        body: MouseRegion(
          onHover: (_) => _showControls(),
          child: LayoutBuilder(
            builder: (context, c) {
              final spots = multiLayout(alone ? 2 : _tiles.length, c.biggest);
              return Stack(
                children: [
                  for (final (i, t) in _tiles.indexed)
                    Positioned.fromRect(
                      key: t.key,
                      rect: _large && t == _active ? Offset.zero & c.biggest : spots[i],
                      child: Offstage(offstage: _large && t != _active, child: _screen(t)),
                    ),
                  if (alone)
                    Positioned.fromRect(
                      rect: spots[1],
                      child: _AddPanel(note: note, onPressed: () => _add(warned: note != null)),
                    ),
                  Align(alignment: Alignment.topCenter, child: _fade(_topBar())),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _fade(Widget child) => ExcludeFocus(
    child: AnimatedOpacity(
      opacity: _controls ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      child: IgnorePointer(ignoring: !_controls, child: child),
    ),
  );

  Widget _topBar() {
    final l = context.l10n;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 18),
          child: Row(
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                color: Colors.white,
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.multiView,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white),
                ),
              ),
              if (_tiles.length > 1 && _tiles.length < maxScreens)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: actionBlue, foregroundColor: Colors.white),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(l.addChannel),
                  onPressed: _add,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _screen(_Tile t) {
    final s = t.session;
    final active = t == _active;
    return Focus(
      focusNode: t.focus,
      autofocus: t == _tiles.first,
      canRequestFocus: !_large || active,
      onFocusChange: (on) {
        if (!on || !mounted) return;
        _listen(t);
        _showControls();
      },
      onKeyEvent: (_, e) => _onKey(t, e),
      child: Semantics(
        label: splitDisplayName(s.title).title,
        selected: active,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _onTap(t),
          onDoubleTap: () => _toggleLarge(t),
          child: ListenableBuilder(
            listenable: s,
            builder: (context, _) => Stack(
              fit: StackFit.expand,
              children: [
                Video(
                  controller: s.controller,
                  controls: NoVideoControls,
                  wakelock: false, // see PlayerSession
                  pauseUponEnteringBackgroundMode: !Platform.isWindows,
                  resumeUponEnteringForegroundMode: true,
                ),
                if (s.error == null && (s.opening || s.reconnectAttempt > 0 || s.player.state.buffering))
                  const Center(child: CircularProgressIndicator()),
                if (s.error != null) _Failure(session: s),
                if (s.lighter != null && s.error == null)
                  Center(
                    child: FilledButton.tonal(
                      onPressed: () => s.playVariant(s.lighter!),
                      child: Text(context.l10n.lighterQuality),
                    ),
                  ),
                // Which one is heard, at a glance.
                if (active && _tiles.length > 1 && !_large)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(border: Border.all(color: accent, width: 2.5)),
                    ),
                  ),
                Align(alignment: Alignment.bottomCenter, child: _fade(_tileBar(t))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tileBar(_Tile t) {
    final l = context.l10n;
    final several = _tiles.length > 1;
    Widget button(IconData icon, String tooltip, VoidCallback onPressed) => IconButton(
      tooltip: tooltip,
      color: Colors.white,
      iconSize: 22,
      icon: Icon(icon),
      onPressed: onPressed,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 18, 4, 4),
        child: Row(
          children: [
            Icon(
              t == _active ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              size: 20,
              color: t == _active ? Colors.white : Colors.white54,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                splitDisplayName(t.session.title).title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Colors.white),
              ),
            ),
            button(Icons.swap_horiz_rounded, l.changeChannel, () => _change(t)),
            if (several) ...[
              button(
                _large ? Icons.grid_view_rounded : Icons.open_in_full_rounded,
                _large ? l.showAllScreens : l.enlarge,
                () => _toggleLarge(t),
              ),
              button(Icons.close_rounded, l.removeScreen, () => _remove(t)),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddPanel extends StatelessWidget {
  const _AddPanel({required this.note, required this.onPressed});

  /// What may go wrong with one more stream.
  final String? note;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TvButton(label: context.l10n.addChannel, icon: Icons.add_rounded, primary: true, onPressed: onPressed),
            if (note != null) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  note!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _Failure extends StatelessWidget {
  const _Failure({required this.session});

  final PlayerSession session;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black87,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              playbackErrorMessage(context.l10n, session.error!),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: Text(context.l10n.retry),
              onPressed: session.retry,
            ),
          ],
        ),
      ),
    ),
  );
}
