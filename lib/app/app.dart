import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/accounts/add_account_screen.dart';
import '../features/profiles/profile_screens.dart';
import '../features/shell/shell_screen.dart';
import '../l10n/app_localizations.dart';
import '../ui/theme.dart';
import 'providers.dart';

class OpliApp extends ConsumerWidget {
  const OpliApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tv = ref.watch(isTvProvider);
    final locale = ref.watch(localeProvider).value;
    final themeMode = ref.watch(themeModeProvider).value ?? ThemeMode.dark;
    return MaterialApp(
      onGenerateTitle: (c) => AppLocalizations.of(c).appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, tv: tv),
      darkTheme: buildTheme(Brightness.dark, tv: tv),
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        // Remote OK and game pads activate like Enter.
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      home: const _RootGate(),
    );
  }
}

/// Shows the welcome screen until an account exists, then the main shell.
class _RootGate extends ConsumerStatefulWidget {
  const _RootGate();

  @override
  ConsumerState<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<_RootGate> {
  @override
  void initState() {
    super.initState();
    // SYN-05: background refresh of stale catalogs, never blocking.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(syncServiceProvider).startAutoSync();
      ref.read(linkServiceProvider).start();
    });
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(linkServiceProvider).foreground = true,
      onPause: () => ref.read(linkServiceProvider).foreground = false,
    );
  }

  late final AppLifecycleListener _lifecycle;

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final profiles = ref.watch(profilesProvider);
    final chosen = ref.watch(profileChosenProvider);
    if (profiles.value == null) return const Scaffold(body: SizedBox.shrink());
    return accounts.when(
      loading: () => const Scaffold(body: SizedBox.shrink()),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (list) {
        if (list.isEmpty) return const AddAccountScreen(firstRun: true);
        // PRO-02: skipped when there is a single profile.
        if (profiles.value!.length > 1 && !chosen) {
          return ProfilePickerScreen(onPicked: () {});
        }
        return const ShellScreen();
      },
    );
  }
}
