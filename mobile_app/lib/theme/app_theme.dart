import 'package:flutter/material.dart';

import 'apex_motion.dart';
import 'appearance.dart';

abstract final class AppColors {
  static const primary = Color(0xFF075FC6);
  static const muted = Color(0xFF456271);
  static const success = Color(0xFF18724C);
  static const mint = Color(0xFFC8F1DB);
  static const night = Color(0xFF143644);
}

abstract final class AppTheme {
  static ThemeData get light => build(Brightness.light);
  static ThemeData get dark => build(Brightness.dark);

  static ThemeData build(Brightness brightness, {ApexStyle? style}) {
    final selected = style ?? ApexAppearance.current.value.style;
    final minimal = selected == ApexStyle.minimal;
    final seed = switch (selected) {
      ApexStyle.energetic => AppColors.primary,
      ApexStyle.calm => const Color(0xff267570),
      ApexStyle.minimal => const Color(0xff466269),
    };
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    ).copyWith(
      primary:
          !dark && selected == ApexStyle.energetic ? AppColors.primary : null,
      onSurface: Color(dark ? 0xFFE9F7FA : 0xFF112E48),
      onSurfaceVariant: Color(dark ? 0xFFB7CFD9 : 0xFF445E72),
      surfaceContainerLow: Color(dark ? 0xFF12313C : 0xFFEDF5FA),
      surfaceContainerHigh: Color(dark ? 0xFF204451 : 0xFFE4F0FA),
      surfaceContainerHighest: Color(dark ? 0xFF2C505C : 0xFFDCEBF4),
      onPrimary: !dark && selected == ApexStyle.energetic ? Colors.white : null,
      secondary: dark ? const Color(0xff70decb) : const Color(0xff006F67),
      onSecondary: dark ? const Color(0xff003831) : Colors.white,
      surface: dark ? const Color(0xff102B35) : const Color(0xffFFFFFF),
      surfaceContainer:
          dark ? const Color(0xff193945) : const Color(0xffF1F7FB),
      surfaceContainerLowest:
          dark ? const Color(0xff12333E) : const Color(0xffFFFFFF),
      outlineVariant: dark ? const Color(0xff42636E) : const Color(0xffDCE8EF),
      primaryContainer: Color(dark ? 0xFF164F63 : 0xFFDDEEFF),
      onPrimaryContainer: Color(dark ? 0xFFDCF7FF : 0xFF123866),
      secondaryContainer: Color(dark ? 0xFF174D47 : 0xFFD2F4EB),
      onSecondaryContainer: Color(dark ? 0xFFC9F4F2 : 0xFF133C42),
      tertiary: Color(dark ? 0xFFFFCF96 : 0xFF87521D),
      onTertiary: Color(dark ? 0xFF492800 : 0xFFFFFFFF),
      tertiaryFixed: const Color(0xFFFFDFB8),
      tertiaryFixedDim: const Color(0xFFFABE78),
      onTertiaryFixed: const Color(0xFF2D1600),
      onTertiaryFixedVariant: const Color(0xFF603807),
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
          dark ? const Color(0xff0B202A) : const Color(0xffF5F9FD),
      appBarTheme: AppBarTheme(
        backgroundColor:
            dark ? const Color(0xff0B202A) : const Color(0xffF5F9FD),
        elevation: 0,
        titleTextStyle: TextStyle(fontFamily: 'Vazirmatn', fontWeight: FontWeight.w700,
          fontSize: 18, color: scheme.onSurface),
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
      ),
      textTheme: const TextTheme(
        displaySmall: TextStyle(fontSize: 36, height: 1.2, fontWeight: FontWeight.w700),
        headlineMedium: TextStyle(fontSize: 24, height: 1.42, fontWeight: FontWeight.w700),
        headlineSmall: TextStyle(fontSize: 20, height: 1.45, fontWeight: FontWeight.w700),
        titleLarge: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w700),
        titleMedium: TextStyle(fontSize: 14, height: 1.46, fontWeight: FontWeight.w600),
        titleSmall: TextStyle(fontSize: 13, height: 1.46, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(fontSize: 14, height: 1.5, fontWeight: FontWeight.w400),
        bodyMedium: TextStyle(fontSize: 12.5, height: 1.55, fontWeight: FontWeight.w400),
        bodySmall: TextStyle(fontSize: 12, height: 1.5),
        labelLarge: TextStyle(fontSize: 13, height: 1.42, fontWeight: FontWeight.w600),
        labelMedium: TextStyle(fontSize: 13, height: 1.4),
        labelSmall: TextStyle(fontSize: 12, height: 1.45),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.secondary,
        subtitleTextStyle: TextStyle(fontFamily: 'Vazirmatn', color: scheme.onSurfaceVariant, height: 1.5, fontSize: 12),
        horizontalTitleGap: 9,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(), collapsedShape: const Border(),
        iconColor: scheme.primary, collapsedIconColor: scheme.onSurfaceVariant,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      dialogTheme: DialogThemeData(backgroundColor: scheme.surface),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface, showDragHandle: true),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.secondary, linearTrackColor: scheme.secondaryContainer,
        linearMinHeight: 7, borderRadius: BorderRadius.circular(8),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: minimal || dark ? 0 : 2,
        shadowColor: scheme.primary.withValues(alpha: .14),
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .78)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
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
        fillColor: scheme.surfaceContainerLow,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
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
        height: 62,
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
