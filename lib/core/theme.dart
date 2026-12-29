import 'package:material_ui/material_ui.dart';

class C {
  static const emerald = Color(0xFF0F8A5F);
  static const emeraldDark = Color(0xFF0A5C44);
  static const turquoise = Color(0xFF1698A5);
  static const orange = Color(0xFFE08A2E);
  static const beige = Color(0xFFFBF5E9);
  static const ink = Color(0xFF1E2B28);
  static const board = Color(0xFF12382F);
}

ThemeData buildTheme({required bool dark}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: C.emerald,
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: dark ? const Color(0xFF63D2A6) : C.emerald,
    secondary: dark ? const Color(0xFF6FCFDA) : C.turquoise,
    tertiary: dark ? const Color(0xFFFFB870) : const Color(0xFFA85A0B),
    surface: dark ? const Color(0xFF14201D) : C.beige,
    surfaceContainerLow: dark ? const Color(0xFF1C2B27) : Colors.white,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Tajawal');
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const btnText = TextStyle(fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700);
  // Contour visible au focus : indispensable avec une télécommande.
  final focusSide = WidgetStateProperty.resolveWith<BorderSide?>((s) =>
      s.contains(WidgetState.focused) ? const BorderSide(color: C.orange, width: 3) : null);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: base.textTheme.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 1,
      titleTextStyle: TextStyle(
          fontFamily: 'Tajawal', fontSize: 21, fontWeight: FontWeight.w800, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18), side: BorderSide(color: scheme.outlineVariant)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(56, 50), shape: shape, textStyle: btnText)
            .copyWith(side: focusSide)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(56, 50), shape: shape, textStyle: btnText).copyWith(
            side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused)
                ? const BorderSide(color: C.orange, width: 3)
                : BorderSide(color: scheme.outline)))),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: btnText).copyWith(side: focusSide)),
    iconButtonTheme:
        IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48)).copyWith(side: focusSide)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
