import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'nexus_colors.dart';

class NexusTheme {
  NexusTheme._();

  static ThemeData darkTheme({required bool isArabic}) {
    final base = ThemeData.dark(useMaterial3: true);
    TextTheme textTheme;
    try {
      textTheme = isArabic
          ? GoogleFonts.cairoTextTheme(base.textTheme)
          : GoogleFonts.plusJakartaSansTextTheme(base.textTheme);
    } catch (_) {
      textTheme = base.textTheme;
    }

    textTheme = textTheme.apply(
      bodyColor: NexusColors.textPrimary,
      displayColor: NexusColors.textPrimary,
    );

    return base.copyWith(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: NexusColors.bgDeep,
      primaryColor: NexusColors.cyan,
      colorScheme: const ColorScheme.dark(
        primary: NexusColors.cyan,
        secondary: NexusColors.blue,
        tertiary: NexusColors.purple,
        surface: NexusColors.bgNavy,
        error: NexusColors.rose,
        onPrimary: NexusColors.bgDeep,
        onSecondary: NexusColors.textPrimary,
        onSurface: NexusColors.textPrimary,
        onError: NexusColors.textPrimary,
      ),
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: NexusColors.textPrimary),
        titleTextStyle: TextStyle(
          color: NexusColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: NexusColors.bgCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: NexusColors.glassBorderSubtle),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NexusColors.bgSurface.withValues(alpha: 0.65),
        hintStyle: const TextStyle(color: NexusColors.textMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NexusColors.glassBorderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NexusColors.glassBorderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NexusColors.cyan, width: 1.5),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return NexusColors.bgDeep;
          }
          return NexusColors.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return NexusColors.cyan;
          }
          return NexusColors.bgSurface;
        }),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: NexusColors.cyan,
        inactiveTrackColor: NexusColors.bgSurface,
        thumbColor: NexusColors.cyanBright,
      ),
      dividerTheme: const DividerThemeData(
        color: NexusColors.glassBorderSubtle,
        thickness: 1,
      ),
    );
  }
}
