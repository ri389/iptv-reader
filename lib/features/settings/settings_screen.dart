import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/catalog/languages.dart';
import '../../data/db/database.dart';
import '../../data/kinds.dart';
import '../../data/link/link_store.dart';
import '../../data/playback_settings.dart';
import '../../data/sync/sync_service.dart';
import '../../ui/cached_image.dart';
import '../../ui/focus.dart';
import '../../ui/layout.dart';
import '../../ui/widgets.dart';
import '../accounts/add_account_screen.dart';
import '../downloads/download_actions.dart';
import '../link/link_screens.dart';
import '../parental/category_prefs_screen.dart';
import '../parental/pin_dialogs.dart';
import '../profiles/profile_screens.dart';

final _syncIntervalProvider = StreamProvider<int>((ref) => ref
    .watch(databaseProvider)
    .watchSetting(SyncService.intervalKey)
    .map((v) => int.tryParse(v ?? '') ?? SyncService.defaultIntervalHours));

/// Pictures kept on the device (REG-05).
final _cacheSizeProvider = FutureProvider.autoDispose<int>((ref) => imageStore.size());

/// Settings as a page of their own, on phones.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Without any account left, the sign-in screen below takes over.
    ref.listen(accountsProvider, (_, next) {
      if (next.value?.isEmpty ?? false) Navigator.of(context).popUntil((r) => r.isFirst);
    });
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.navSettings)),
      body: const SafeArea(top: false, child: SettingsScreen()),
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final db = ref.read(databaseProvider);
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final active = ref.watch(activeAccountProvider).value;
    final locale = ref.watch(localeProvider).value;
    final theme = ref.watch(themeModeProvider).value ?? ThemeMode.dark;
    final hw = ref.watch(hardwareDecodingProvider).value ?? true;
    final interval = ref.watch(_syncIntervalProvider).value ?? SyncService.defaultIntervalHours;

    String labelOf<T>(List<(T, String)> options, T value) =>
        options.where((o) => o.$1 == value).firstOrNull?.$2 ?? options.first.$2;
    final intervals = [(0, l.disabled), for (final h in [6, 12, 24, 48]) (h, l.everyHours(h))];
    final languages = [('', l.languageSystem), ('fr', 'Français'), ('en', 'English')];
    final buffer = ref.watch(bufferModeProvider).value ?? BufferMode.normal;
    final buffers = [
      (BufferMode.normal, l.bufferNormal),
      (BufferMode.low, l.bufferLow),
      (BufferMode.high, l.bufferHigh),
    ];
    final profile = ref.watch(activeProfileIdProvider);
    final audio = ref.watch(profileSettingProvider('audioLang')).value ?? '';
    final subtitles = ref.watch(profileSettingProvider('subtitleLang')).value ?? '';
    List<(String, String)> tracks(String current, List<(String, String)> first) => [
          ...first,
          for (final e in trackLanguages.entries) (e.key, e.value),
          // Chosen in the player among what a film offered.
          if (current.isNotEmpty && current != 'off' && !trackLanguages.containsKey(current)) (current, current),
        ];
    final audios = tracks(audio, [('', l.languageOfStream)]);
    final subtitleChoices = tracks(subtitles, [('', l.languageOfStream), ('off', l.tracksOff)]);
    final cache = ref.watch(_cacheSizeProvider).value;
    final themes = [(ThemeMode.dark, l.themeDark), (ThemeMode.light, l.themeLight)];

    return FocusTraversalGroup(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (isWide(context)) ScreenHeader(l.navSettings),
          SectionTitle(
            l.accounts,
            trailing: TvButton(
              label: l.addAccount,
              icon: Icons.add,
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => const AddAccountScreen())),
            ),
          ),
          for (final a in accounts) _AccountCard(account: a, active: a.id == active?.id),
          SectionTitle(l.linkedDevices),
          const _LinkedDevicesSection(),
          SectionTitle(l.profiles),
          const _ProfilesSection(),
          SectionTitle(l.general),
          _Group(children: [
            _PickerTile<String>(
              icon: Icons.language,
              title: l.language,
              value: locale?.languageCode ?? '',
              options: languages,
              valueLabel: labelOf(languages, locale?.languageCode ?? ''),
              onChanged: (v) => db.setSetting('locale', v.isEmpty ? null : v),
            ),
            _PickerTile<ThemeMode>(
              icon: Icons.dark_mode_outlined,
              title: l.theme,
              value: theme,
              options: themes,
              valueLabel: labelOf(themes, theme),
              onChanged: (v) => db.setSetting('theme', v == ThemeMode.light ? 'light' : 'dark'),
            ),
            _PickerTile<int>(
              icon: Icons.sync,
              title: l.autoRefresh,
              value: interval,
              options: intervals,
              valueLabel: labelOf(intervals, interval),
              onChanged: (v) => db.setSetting(SyncService.intervalKey, '$v'),
            ),
            if (ref.watch(isTvProvider))
              SwitchListTile(
                secondary: const Icon(Icons.mouse_outlined),
                title: Text(l.tvPointer),
                subtitle: Text(l.tvPointerHint),
                value: ref.watch(tvPointerProvider).value ?? false,
                onChanged: (v) => setTvPointer(ref, v),
              ),
            if (Platform.isWindows)
              SwitchListTile(
                secondary: const Icon(Icons.push_pin_outlined),
                title: Text(l.alwaysOnTop),
                value: ref.watch(alwaysOnTopProvider).value ?? false,
                onChanged: (v) => db.setSetting('alwaysOnTop', '$v'),
              ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: Text(l.clearCache),
              subtitle: Text(cache == null ? l.checking : l.cacheSize(formatBytes(l, cache))),
              onTap: () async {
                await imageStore.clear();
                ref.invalidate(_cacheSizeProvider);
                if (context.mounted) showMessage(context, l.cacheCleared);
              },
            ),
          ]),
          SectionTitle(l.playback),
          _Group(children: [
            SwitchListTile(
              secondary: const Icon(Icons.network_check_rounded),
              title: Text(l.dataSaver),
              subtitle: Text(l.dataSaverHint),
              value: ref.watch(dataSaverProvider).value ?? false,
              onChanged: (v) => db.setSetting('dataSaver', '$v'),
            ),
            if (Platform.isAndroid && !ref.watch(isTvProvider))
              SwitchListTile(
                secondary: const Icon(Icons.signal_cellular_alt_rounded),
                title: Text(l.warnMobileData),
                value: ref.watch(warnMobileDataProvider).value ?? true,
                onChanged: (v) => db.setSetting('warnMobileData', '$v'),
              ),
            _PickerTile<BufferMode>(
              icon: Icons.hourglass_bottom_rounded,
              title: l.buffer,
              value: buffer,
              options: buffers,
              valueLabel: labelOf(buffers, buffer),
              onChanged: (v) => db.setSetting('buffer', v.name),
            ),
            _PickerTile<String>(
              icon: Icons.record_voice_over_outlined,
              title: l.preferredAudio,
              value: audio,
              options: audios,
              valueLabel: labelOf(audios, audio),
              onChanged: (v) => db.setSetting('audioLang', v.isEmpty ? null : v, profileId: profile),
            ),
            _PickerTile<String>(
              icon: Icons.subtitles_outlined,
              title: l.preferredSubtitles,
              value: subtitles,
              options: subtitleChoices,
              valueLabel: labelOf(subtitleChoices, subtitles),
              onChanged: (v) => db.setSetting('subtitleLang', v.isEmpty ? null : v, profileId: profile),
            ),
            if (Platform.isWindows)
              ListTile(
                leading: const Icon(Icons.folder_open_rounded),
                title: Text(l.recordFolder),
                subtitle: Text(ref.watch(recordFolderProvider).value ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final folder = await getDirectoryPath(initialDirectory: ref.read(recordFolderProvider).value);
                  if (folder != null) await db.setSetting('recordFolder', folder);
                },
              ),
            SwitchListTile(
              secondary: const Icon(Icons.memory),
              title: Text(l.hardwareDecoding),
              value: hw,
              onChanged: (v) => db.setSetting('hwdec', '$v'),
            ),
            if (ref.watch(isTvProvider))
              SwitchListTile(
                secondary: const Icon(Icons.speed_rounded),
                title: Text(l.directVideo),
                subtitle: Text(l.directVideoHint),
                value: ref.watch(directVideoProvider).value ?? true,
                onChanged: hw ? (v) => db.setSetting('directVideo', '$v') : null,
              ),
          ]),
          SectionTitle(l.parentalControl),
          _ParentalSection(account: active),
          SectionTitle(l.about),
          _Group(children: [
            if (ref.watch(screenProvider).value case final s? when ref.watch(isTvProvider))
              ListTile(
                leading: const Icon(Icons.tv_rounded),
                title: Text(l.screenDrawn('${s['width']} × ${s['height']}')),
                subtitle: Text(l.screenOfTv(
                  '${s['panelWidth']} × ${s['panelHeight']}',
                  '${s['uiWidth']} × ${s['uiHeight']}',
                  '${s['abi']}',
                )),
              ),
            ListTile(
              leading: const Icon(Icons.gavel_outlined),
              title: Text(l.legal),
              subtitle: Text(l.readLegal),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDialog<void>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text(l.legal),
                  content: Text(l.legalText),
                  actions: [
                    TextButton(autofocus: true, onPressed: () => Navigator.pop(c), child: Text(l.close)),
                  ],
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(l.licenses),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(context: context, applicationName: l.appTitle),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Settings rows grouped on one surface, the way system settings look.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pageGutter(context)),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 56, color: scheme.outlineVariant.withValues(alpha: 0.4)),
            c,
          ],
        ]),
      ),
    );
  }
}

/// One setting: shows the current value, opens the list of choices.
class _PickerTile<T> extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.valueLabel,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final T value;
  final String valueLabel;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDialog<T>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(title),
        children: [
          for (final (v, label) in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, v),
              child: Row(children: [
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(label))),
                if (v == value) Icon(Icons.check, color: Theme.of(c).colorScheme.primary),
              ]),
            ),
        ],
      ),
    );
    if (picked != null && picked != value) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(valueLabel),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _pick(context),
      );
}

/// Devices that share accounts, favorites and resume points (CPT-10, REG-08).
class _LinkedDevicesSection extends ConsumerWidget {
  const _LinkedDevicesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final host = ref.watch(isLinkHostProvider);
    final devices = ref.watch(linkedDevicesProvider).value ?? const [];
    final locale = Localizations.localeOf(context).toLanguageTag();

    String status(LinkedDevice d) {
      if (host) return l.linkActive;
      final last = ref.watch(linkLastSyncProvider(d.id)).value;
      return l.lastSync(last == null ? l.never : DateFormat.yMMMd(locale).add_Hm().format(last));
    }

    return _Group(children: [
      for (final d in devices)
        ListTile(
          leading: Icon(host ? Icons.smartphone : Icons.devices),
          title: Text(d.name),
          subtitle: Text(status(d)),
          trailing: IconButton(
            tooltip: l.linkRemove,
            icon: const Icon(Icons.link_off),
            onPressed: () async {
              if (await confirmDialog(context, message: l.linkRemoveConfirm(d.name), confirmLabel: l.linkRemove)) {
                await ref.read(linkServiceProvider).unlink(d);
              }
            },
          ),
        ),
      ListTile(
        leading: Icon(host ? Icons.qr_code : Icons.qr_code_scanner),
        title: Text(host ? l.linkWithPhone : l.linkScan),
        subtitle: Text(l.linkExplain),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openLinkScreen(context, ref),
      ),
    ]);
  }
}

/// Status, expiry, connections and actions of one account (CPT-05..07, SYN-04).
class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.account, required this.active});

  final AccountRow account;
  final bool active;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    // The password can be read there.
    if (!await requirePin(context, ref) || !context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AddAccountScreen(edit: account)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final dateFmt = DateFormat.yMMMd(locale);
    final sync = ref.watch(syncProgressProvider(account.id)).value;
    final syncing = sync != null && !sync.done;
    final lines = <String>[
      account.kind == AccountKind.xtream.index ? l.tabXtream : 'M3U',
      if (account.status != null) l.accountStatus(account.status!),
      if (account.kind == AccountKind.xtream.index)
        account.expiresAt == null ? l.noExpiry : l.expiresOn(dateFmt.format(account.expiresAt!.toLocal())),
      if (account.maxConnections != null)
        l.connections('${account.activeConnections ?? '?'}', '${account.maxConnections}'),
      l.lastSync(account.lastSyncAt == null ? l.never : DateFormat.yMMMd(locale).add_Hm().format(account.lastSyncAt!)),
      if (account.lastSkipped > 0) l.skippedEntries(account.lastSkipped),
      if (account.lastSyncError != null) failureKindMessage(l, account.lastSyncError),
    ];

    return Card(
      margin: EdgeInsets.symmetric(horizontal: pageGutter(context), vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: active ? BorderSide(color: theme.colorScheme.primary, width: 2) : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(account.name, style: theme.textTheme.titleLarge)),
              if (active) Chip(label: Text(l.activeAccount)),
            ]),
            const SizedBox(height: 6),
            for (final line in lines) Text(line, style: theme.textTheme.bodyMedium),
            if (syncing) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: sync.progress <= 0 ? null : sync.progress),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (!active)
                TvButton(
                  label: l.switchAccount,
                  icon: Icons.swap_horiz,
                  primary: true,
                  onPressed: () => setActiveAccount(ref, account.id),
                ),
              TvButton(
                label: l.refresh,
                icon: Icons.refresh,
                onPressed: syncing ? null : () => unawaited(ref.read(syncServiceProvider).sync(account.id)),
              ),
              TvButton(label: l.editAccount, icon: Icons.edit_outlined, onPressed: () => _edit(context, ref)),
              TvButton(
                label: l.deleteAccount,
                icon: Icons.delete_outline,
                onPressed: () async {
                  if (!await requirePin(context, ref)) return;
                  if (!context.mounted) return;
                  if (await confirmDialog(context,
                      message: l.deleteAccountConfirm(account.name), confirmLabel: l.delete)) {
                    await deleteAccount(ref, account);
                  }
                },
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// PIN, session unlock and category management (PAR-01, PAR-02, DIR-08).
class _ParentalSection extends ConsumerWidget {
  const _ParentalSection({required this.account});

  final AccountRow? account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final hasPin = ref.watch(hasPinProvider).value ?? false;
    final unlocked = ref.watch(parentalUnlockedProvider);
    final pins = ref.read(pinServiceProvider);
    ListTile tile(IconData icon, String label, VoidCallback onTap) =>
        ListTile(leading: Icon(icon), title: Text(label), trailing: const Icon(Icons.chevron_right), onTap: onTap);
    return _Group(children: [
      if (!hasPin)
        tile(Icons.pin_outlined, l.setPin, () => setNewPin(context, ref))
      else ...[
        tile(Icons.pin_outlined, l.changePin, () async {
          if (await requirePin(context, ref) && context.mounted) await setNewPin(context, ref);
        }),
        tile(Icons.no_encryption_outlined, l.removePin, () async {
          if (!await requirePin(context, ref)) return;
          await pins.removePin();
          if (context.mounted) showMessage(context, l.pinRemoved);
        }),
        if (unlocked)
          tile(Icons.lock_outline, l.lockAgain, () => ref.read(parentalUnlockedProvider.notifier).lock())
        else
          tile(Icons.lock_open, l.unlockContent, () async {
            if (await requirePin(context, ref) && context.mounted) showMessage(context, l.contentUnlocked);
          }),
      ],
      if (account != null)
        tile(Icons.category_outlined, l.manageCategories, () async {
          if (!await requirePin(context, ref) || !context.mounted) return;
          await Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => CategoryPrefsScreen(account: account!)));
        }),
    ]);
  }
}

/// Profiles: switch, edit, add (PRO-01).
class _ProfilesSection extends ConsumerWidget {
  const _ProfilesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final profiles = ref.watch(profilesProvider).value ?? const [];
    final activeId = ref.watch(activeProfileIdProvider);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pageGutter(context)),
      child: Wrap(spacing: 12, runSpacing: 12, children: [
        for (final p in profiles)
          InputChip(
            avatar: ProfileAvatar(avatar: p.avatar, size: 24),
            label: Text(p.name),
            selected: p.id == activeId,
            onPressed: () => p.id == activeId ? editProfile(context, ref, p) : switchProfile(ref, p.id),
            onDeleted: () => editProfile(context, ref, p),
            deleteIcon: const Icon(Icons.edit, size: 18),
            deleteButtonTooltipMessage: l.editProfile,
          ),
        TvButton(label: l.addProfile, icon: Icons.person_add_alt, onPressed: () => editProfile(context, ref, null)),
      ]),
    );
  }
}
