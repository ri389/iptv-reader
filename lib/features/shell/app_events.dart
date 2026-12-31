import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/db/database.dart';
import '../../data/errors.dart';
import '../../data/kinds.dart';
import '../../platform/platform_bridge.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../home/home_screen.dart';
import '../parental/pin_dialogs.dart';
import '../player/play_request.dart';
import '../player/player_screen.dart';

/// Playlist the app was started with, on Windows (PLT-08).
final startFileProvider = Provider<String?>((ref) => null);

/// What reaches the app from outside its screens: reminders, notifications,
/// entries of the TV's home screen, playlists opened from Windows.
class AppEvents extends ConsumerStatefulWidget {
  const AppEvents({super.key, required this.ready, required this.child});

  /// An account and a profile are there: something can be played.
  final bool ready;
  final Widget child;

  @override
  ConsumerState<AppEvents> createState() => _AppEventsState();
}

class _AppEventsState extends ConsumerState<AppEvents> {
  late final StreamSubscription<ReminderRow> _due;
  late final AppLifecycleListener _lifecycle;
  bool _onScreen = true;

  /// Waits for [AppEvents.ready].
  Future<void> Function()? _pending;

  @override
  void initState() {
    super.initState();
    final reminders = ref.read(reminderServiceProvider);
    _due = reminders.due.listen(_onDue);
    _lifecycle = AppLifecycleListener(
      onShow: () {
        _onScreen = true;
        _setViewer();
      },
      onHide: () {
        _onScreen = false;
        _setViewer();
        _publishWatchNext();
      },
    );
    PlatformBridge.listen(onLink: _onLink, onFile: _addFile);
    final notifier = ref.read(notifierProvider)..onOpen = _onReminderPressed;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _setViewer();
      unawaited(reminders.start());
      unawaited(notifier.start());
      final file = ref.read(startFileProvider);
      if (file != null) unawaited(_addFile(file));
      final link = await PlatformBridge.takeLink();
      if (link != null) _onLink(link);
    });
  }

  @override
  void didUpdateWidget(AppEvents oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && _pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runPending());
    }
  }

  @override
  void dispose() {
    _publishTimer?.cancel();
    unawaited(_due.cancel());
    _lifecycle.dispose();
    super.dispose();
  }

  void _setViewer() =>
      ref.read(reminderServiceProvider).viewer = _onScreen ? ref.read(activeProfileIdProvider) : null;

  void _whenReady(Future<void> Function() action) {
    _pending = action;
    if (widget.ready) _runPending();
  }

  void _runPending() {
    final action = _pending;
    if (action == null || !mounted || !widget.ready) return;
    _pending = null;
    unawaited(action());
  }

  // ---- reminders (EPG-08) -------------------------------------------------------------

  Future<void> _onDue(ReminderRow r) async {
    if (!mounted) return;
    // Under a small window, the question would not be seen.
    if (PlatformBridge.pip.value) return ref.read(notifierProvider).schedule(r);
    final l = context.l10n;
    final watch = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.notifications_active_rounded),
        title: Text(l.reminderDue(r.title)),
        content: Text(splitDisplayName(r.channelName).title, textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.close)),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, true), child: Text(l.watch)),
        ],
      ),
    );
    if (watch ?? false) await _openReminder(r);
  }

  Future<void> _onReminderPressed(int id) async {
    final r = await ref.read(reminderServiceProvider).byId(id);
    if (r != null) _whenReady(() => _openReminder(r));
  }

  Future<void> _openReminder(ReminderRow r) async {
    if (r.profileId != ref.read(activeProfileIdProvider)) return;
    final db = ref.read(databaseProvider);
    final account = await db.accountById(r.accountId);
    final channel = await db.channelByKey(r.accountId, r.channelKey);
    if (account == null || channel == null) return;
    if (!await _allowed(account, ContentKind.live, channel.categoryId) || !mounted) return;
    await _closePlayer();
    if (mounted) await openPlayer(context, LivePlayRequest(account, channels: [channel], index: 0));
  }

  /// Asks for the PIN when the category is locked (PAR-03).
  Future<bool> _allowed(AccountRow account, ContentKind kind, String category) async {
    final scope = (accountId: account.id, kind: kind);
    // Listened to meanwhile: a provider nobody listens to is paused.
    final categories = ref.listenManual(categoriesProvider(scope).future, (_, _) {});
    final prefs = ref.listenManual(categoryPrefsProvider.future, (_, _) {});
    try {
      await categories.read();
      await prefs.read();
      if (!mounted) return false;
      final excluded = ref.read(excludedCategoriesProvider(scope));
      if (excluded != null && !excluded.contains(category)) return true;
    } finally {
      categories.close();
      prefs.close();
    }
    return mounted && await requirePin(context, ref);
  }

  /// One stream at a time (LEC-21).
  Future<void> _closePlayer() async {
    ref.read(playerSlotProvider).close?.call();
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  // ---- home screen of the TV (PLT-03) ----------------------------------------------------

  Timer? _publishTimer;
  List<Map<String, Object?>> _watchNext = const [];

  void _onContinue(AccountRow account, int profile, List<ProgressRow> rows) {
    _watchNext = [
      for (final p in rows)
        {
          'link': Uri(scheme: 'iptvreader', host: 'resume', queryParameters: {
            'p': '$profile',
            'a': '${account.id}',
            'k': '${p.kind}',
            's': p.stableKey,
          }).toString(),
          'title': splitDisplayName(p.title).title,
          'image': (p.image?.startsWith('http') ?? false) ? p.image : null,
          'position': p.positionMs,
          'duration': p.durationMs,
          'time': p.updatedAt.millisecondsSinceEpoch,
          if (p.kind == ContentKind.episode.index) ...{'season': p.season ?? 1, 'episode': p.episode ?? 1},
        },
    ];
    // While something plays, its position changes every 10 seconds: the row
    // is written once it stops, or when the app leaves the screen.
    _publishTimer?.cancel();
    _publishTimer = Timer(const Duration(seconds: 12), _publishWatchNext);
  }

  void _publishWatchNext() {
    _publishTimer?.cancel();
    if (ref.read(isTvProvider)) unawaited(PlatformBridge.watchNext(_watchNext));
  }

  void _onLink(String link) {
    final uri = Uri.tryParse(link);
    if (uri == null || uri.host != 'resume') return;
    final q = uri.queryParameters;
    final (profile, accountId, kind, key) = (
      int.tryParse(q['p'] ?? ''),
      int.tryParse(q['a'] ?? ''),
      int.tryParse(q['k'] ?? ''),
      q['s'],
    );
    if (profile == null || accountId == null || key == null) return;
    if (kind != ContentKind.movie.index && kind != ContentKind.episode.index) return;
    _whenReady(() async {
      if (profile != ref.read(activeProfileIdProvider)) return;
      final db = ref.read(databaseProvider);
      final account = await db.accountById(accountId);
      final p = await db.progressFor(profile, accountId, ContentKind.values[kind!], key);
      if (account == null || p == null) return;
      final movie = kind == ContentKind.movie.index;
      final category = movie
          ? (await db.movieByKey(accountId, key))?.categoryId
          : (await db.seriesByKey(accountId, p.seriesKey ?? ''))?.categoryId;
      final scope = movie ? ContentKind.movie : ContentKind.series;
      if (category != null && !await _allowed(account, scope, category)) return;
      if (!mounted) return;
      await _closePlayer();
      if (mounted) await resumeEntry(context, ref, account, p);
    });
  }

  // ---- playlists opened from Windows (PLT-08) ------------------------------------------------

  Future<void> _addFile(String path) async {
    if (!mounted || !await File(path).exists() || !mounted) return;
    // Its result would not be seen under a small window.
    if (PlatformBridge.pip.value) await _closePlayer();
    if (!mounted) return;
    final l = context.l10n;
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = ValueNotifier<double?>(null);
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(l.fileOpening),
        content: ValueListenableBuilder(
          valueListenable: progress,
          builder: (_, v, _) => LinearProgressIndicator(value: v),
        ),
      ),
    ));
    String message;
    try {
      final id = await ref.read(accountServiceProvider).addM3uFile(path, onProgress: (p) => progress.value = p);
      if (!mounted) return;
      await setActiveAccount(ref, id);
      message = l.fileAdded;
    } catch (e) {
      debugPrint('Playlist file: ${describeError(e)}');
      message = mounted ? failureMessage(l, e) : '';
    }
    navigator.pop();
    progress.dispose();
    if (mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeProfileIdProvider, (_, _) => _setViewer());
    if (Platform.isWindows) {
      ref.listen(alwaysOnTopProvider, (before, now) {
        final on = now.value ?? false;
        if (on != (before?.value ?? false)) unawaited(PlatformBridge.setAlwaysOnTop(on));
      });
    }
    final account = ref.watch(activeAccountProvider).value;
    if (ref.watch(isTvProvider) && widget.ready && account != null) {
      ref.listen(publicContinueProvider(account.id), (_, rows) {
        if (rows.value != null) _onContinue(account, ref.read(activeProfileIdProvider), rows.value!);
      });
    }
    return widget.child;
  }
}
