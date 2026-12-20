import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Together's palette: blush, lavender and warm neutrals.
abstract final class Palette {
  static const blush = Color(0xFFF2B5C4);
  static const rose = Color(0xFFE07A97);
  static const lavender = Color(0xFFB7A6EC);
  static const plum = Color(0xFF2E2238);
  static const cream = Color(0xFFFBF7F5);
  static const night = Color(0xFF16121B);
  static const nightCard = Color(0xFF221B2A);
  static const live = Color(0xFF34C77B);
  static const amber = Color(0xFFF2B451);
  static const offline = Color(0xFFB3AAB8);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.rose,
    brightness: brightness,
    primary: Palette.rose,
    secondary: Palette.lavender,
    surface: dark ? Palette.night : Palette.cream,
    surfaceContainerLow: dark ? Palette.nightCard : Colors.white,
    onSurface: dark ? const Color(0xFFF4EEF6) : Palette.plum,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  final display = GoogleFonts.frauncesTextTheme(base.textTheme);

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: base.textTheme.copyWith(
      displaySmall: display.displaySmall?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
      headlineMedium: display.headlineMedium?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
      headlineSmall: display.headlineSmall?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
      titleLarge: display.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: display.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface, fontSize: 20),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: Palette.blush.withValues(alpha: dark ? 0.25 : 0.55),
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, color: scheme.onSurface)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
