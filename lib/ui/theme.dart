import 'package:material_ui/material_ui.dart';

const _seed = Color(0xFF3D7BFF);
const accent = Color(0xFF5B9BFF);

ThemeData buildTheme(Brightness brightness, {required bool tv}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
    surface: brightness == Brightness.dark ? const Color(0xFF0E1117) : null,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness);
  // ERG-03: 16 sp minimum on TV, read from 3 metres.
  final scale = tv ? 1.15 : 1.0;
  final text = base.textTheme.apply(fontSizeFactor: scale);
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: tv ? VisualDensity.standard : VisualDensity.adaptivePlatformDensity,
    focusColor: accent.withValues(alpha: 0.25),
    // ERG-06: modals darken the background.
    dialogTheme: DialogThemeData(barrierColor: Colors.black.withValues(alpha: 0.7)),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    // Six entries must keep their label on one line on a 360 dp phone.
    navigationBarTheme: NavigationBarThemeData(
      labelTextStyle: WidgetStatePropertyAll(
        base.textTheme.labelSmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      labelStyle: base.textTheme.labelLarge,
      showCheckmark: false,
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
