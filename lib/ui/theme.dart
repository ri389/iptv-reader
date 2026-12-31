import 'package:material_ui/material_ui.dart';

import 'focus.dart';

const _seed = Color(0xFF3D7BFF);

/// Focus rings, progress bars and other thin blue details.
const accent = Color(0xFF5B93FF);

/// Main actions: white text on it keeps a 4.5:1 contrast.
const actionBlue = Color(0xFF2F69E0);

const titleFont = 'Red Hat Display';
const textFont = 'Red Hat Text';

/// Dark frame, slightly lighter panels on top of it, blue for what is active.
ColorScheme _dark() => ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark).copyWith(
      surface: const Color(0xFF0D0F14),
      surfaceContainerLowest: const Color(0xFF090B0F),
      surfaceContainerLow: const Color(0xFF141822),
      surfaceContainer: const Color(0xFF1B202C),
      surfaceContainerHigh: const Color(0xFF232937),
      surfaceContainerHighest: const Color(0xFF2C3345),
      onSurface: const Color(0xFFE9ECF3),
      onSurfaceVariant: const Color(0xFFA0A8BA),
      outline: const Color(0xFF465069),
      outlineVariant: const Color(0xFF2A3142),
      primary: const Color(0xFF8DB4FF),
      onPrimary: const Color(0xFF06245C),
      secondaryContainer: const Color(0xFF1D3157),
      onSecondaryContainer: const Color(0xFFC6D9FF),
    );

ColorScheme _light() => ColorScheme.fromSeed(seedColor: _seed).copyWith(
      surface: const Color(0xFFE9EDF5),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF8F9FD),
      surfaceContainer: Colors.white,
      surfaceContainerHigh: const Color(0xFFE6EAF4),
      surfaceContainerHighest: const Color(0xFFDADFEC),
      primary: const Color(0xFF2458C4),
      secondaryContainer: const Color(0xFFD6E3FF),
      onSecondaryContainer: const Color(0xFF0D2D6B),
    );

ThemeData buildTheme(Brightness brightness, {required bool tv}) {
  final scheme = brightness == Brightness.dark ? _dark() : _light();
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness, fontFamily: textFont);
  // ERG-03: 16 sp minimum on TV, read from 3 metres.
  // ThemeData leaves the sizes out until it is localised: they are merged here
  // because the component themes below copy these styles.
  final sized = Typography.material2021().englishLike.merge(base.textTheme).apply(fontSizeFactor: tv ? 1.15 : 1.0);
  TextStyle? title(TextStyle? s, FontWeight w) =>
      s?.copyWith(fontFamily: titleFont, fontWeight: w, letterSpacing: -0.2);
  final text = sized.copyWith(
    displaySmall: title(sized.displaySmall, FontWeight.w800),
    headlineLarge: title(sized.headlineLarge, FontWeight.w800),
    headlineMedium: title(sized.headlineMedium, FontWeight.w800),
    headlineSmall: title(sized.headlineSmall, FontWeight.w700),
    titleLarge: title(sized.titleLarge, FontWeight.w700),
    titleMedium: sized.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
    titleSmall: sized.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
    bodyLarge: sized.bodyLarge?.copyWith(letterSpacing: 0),
    bodyMedium: sized.bodyMedium?.copyWith(letterSpacing: 0),
    labelLarge: sized.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
  );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  OutlineInputBorder field(Color c, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: width),
      );
  // ERG-01: the button under the remote or the keyboard has a ring, not only
  // the faint veil of Material.
  WidgetStateProperty<BorderSide?> ring(Color color, [BorderSide? rest]) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.focused) && showFocusRing ? BorderSide(color: color, width: 3) : rest);
  final veil = WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) && showFocusRing
      ? accent.withValues(alpha: 0.45)
      : s.contains(WidgetState.pressed)
          ? scheme.onSurface.withValues(alpha: 0.12)
          : s.contains(WidgetState.hovered)
              ? scheme.onSurface.withValues(alpha: 0.08)
              : null);
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: tv ? VisualDensity.standard : VisualDensity.adaptivePlatformDensity,
    focusColor: accent.withValues(alpha: tv ? 0.38 : 0.25),
    // ERG-06: modals darken the background.
    dialogTheme: DialogThemeData(
      barrierColor: Colors.black.withValues(alpha: 0.7),
      backgroundColor: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: rounded,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: rounded,
      backgroundColor: scheme.surfaceContainerHighest,
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurface),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
    ),
    // Six entries must keep their label on one line on a 360 dp phone.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      height: 70,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? scheme.onSecondaryContainer : scheme.onSurfaceVariant)),
      labelTextStyle: WidgetStatePropertyAll(
        sized.labelSmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: actionBlue,
        foregroundColor: Colors.white,
        shape: rounded,
        textStyle: text.labelLarge,
      ).copyWith(side: ring(brightness == Brightness.dark ? Colors.white : const Color(0xFF0D2D6B))),
    ),
    textButtonTheme: TextButtonThemeData(style: ButtonStyle(side: ring(accent))),
    iconButtonTheme: IconButtonThemeData(style: ButtonStyle(side: ring(accent))),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: scheme.surfaceContainerHigh,
        foregroundColor: scheme.onSurface,
        shape: rounded,
        textStyle: text.labelLarge,
      ).copyWith(side: ring(accent, BorderSide(color: scheme.outlineVariant))),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(rounded),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        overlayColor: veil,
      ),
    ),
    cardTheme: CardThemeData(color: scheme.surfaceContainer, surfaceTintColor: Colors.transparent, elevation: 0),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(4),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
      textStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStatePropertyAll(scheme.onSurfaceVariant.withValues(alpha: 0.4)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: accent,
      dividerColor: scheme.outlineVariant,
      labelStyle: text.titleSmall,
      overlayColor: veil,
      unselectedLabelStyle: text.titleSmall,
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      side: WidgetStateBorderSide.resolveWith((s) => s.contains(WidgetState.focused) && showFocusRing
          ? const BorderSide(color: accent, width: 3)
          : BorderSide(color: scheme.outlineVariant)),
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.secondaryContainer,
      labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
      showCheckmark: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      border: field(scheme.outlineVariant),
      enabledBorder: field(scheme.outlineVariant),
      focusedBorder: field(accent, 2),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
