import 'package:flutter/material.dart';

import 'apex_motion.dart';

abstract final class AppColors {
  static const primary = Color(0xFF494199);
  static const muted = Color(0xFF56526C);
  static const success = Color(0xFF18724C);
  static const mint = Color(0xFFD8F3A8);
  static const night = Color(0xFF202044);
}

abstract final class AppTheme {
  static ThemeData get light => build(Brightness.light);
  static ThemeData get dark => build(Brightness.dark);

  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    ).copyWith(
      surface: dark ? const Color(0xff151735) : const Color(0xfff8f6ff),
      surfaceContainer:
          dark ? const Color(0xff20224a) : const Color(0xffeeebfb),
      surfaceContainerLowest: dark ? const Color(0xff191b3f) : Colors.white,
      outlineVariant: dark ? const Color(0xff625a98) : const Color(0xffd5cdec),
      primaryContainer: Color(dark ? 0xFF3D3375 : 0xFFE5DEFC),
      onPrimaryContainer: Color(dark ? 0xFFF0E8FF : 0xFF291D5B),
      secondaryContainer: Color(dark ? 0xFF233F63 : 0xFFD8F1F1),
      onSecondaryContainer: Color(dark ? 0xFFC9F4F2 : 0xFF133C42),
      tertiaryContainer: Color(dark ? 0xFF523C16 : 0xFFFFE4A8),
      onTertiaryContainer: Color(dark ? 0xFFFFE4A8 : 0xFF332305),
    );
    return ThemeData(
      colorScheme: scheme,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: ApexPageTransitions(),
        TargetPlatform.linux: ApexPageTransitions(),
        TargetPlatform.windows: ApexPageTransitions(),
      }),
      fontFamily: 'Vazirmatn',
      scaffoldBackgroundColor:
          dark ? const Color(0xff11132d) : const Color(0xfff4f1fc),
      appBarTheme: AppBarTheme(
        backgroundColor:
            dark ? const Color(0xff11132d) : const Color(0xfff4f1fc),
        elevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
      ),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          height: 1.42,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.45,
        ),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        bodyLarge: TextStyle(fontSize: 16, height: 1.55),
        bodyMedium: TextStyle(fontSize: 14, height: 1.55),
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        labelSmall: TextStyle(fontSize: 12),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: 1,
        shadowColor: scheme.shadow.withValues(alpha: .13),
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(21),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            )),
        height: 68,
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
