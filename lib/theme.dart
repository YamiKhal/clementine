import 'package:flutter/material.dart';

import 'i18n.dart';

/// Cute white & brown palette.
abstract final class C {
  static const cream = Color(0xFFFBF5EE);
  static const latte = Color(0xFFF2E6D8);
  static const tan = Color(0xFFDDC4A9);
  static const caramel = Color(0xFFC58A5A);
  static const brown = Color(0xFF8B5A3C);
  static const cocoa = Color(0xFF4A2F22);
  static const muted = Color(0xFF9A8171);
  static const sage = Color(0xFF7FA06F);
  static const blush = Color(0xFFD9826F);
  static const honey = Color(0xFFF2C46D);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: C.brown).copyWith(
    primary: C.brown,
    onPrimary: Colors.white,
    primaryContainer: C.latte,
    onPrimaryContainer: C.cocoa,
    secondary: C.caramel,
    onSecondary: Colors.white,
    secondaryContainer: C.latte,
    onSecondaryContainer: C.cocoa,
    tertiary: C.sage,
    surface: C.cream,
    onSurface: C.cocoa,
    onSurfaceVariant: C.muted,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFFFFBF7),
    surfaceContainer: const Color(0xFFFCF6F0),
    surfaceContainerHigh: const Color(0xFFF8F0E7),
    surfaceContainerHighest: C.latte,
    outline: C.tan,
    outlineVariant: C.latte,
    error: C.blush,
  );
  // Bundled fonts (work offline). Arabic UI uses Tajawal; Nunito falls back
  // to Tajawal for Arabic names shown in the English UI and vice versa.
  final family = isAr ? 'Tajawal' : 'Nunito';
  final fallback = isAr ? const ['Nunito'] : const ['Tajawal'];
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.cream,
    fontFamily: family,
    fontFamilyFallback: fallback,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: C.cocoa,
      displayColor: C.cocoa,
      fontFamily: family,
      fontFamilyFallback: fallback,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: C.latte,
      elevation: 0,
      height: 68,
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: C.cocoa),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? C.brown : C.muted,
          )),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.brown,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.brown,
        side: const BorderSide(color: C.tan, width: 1.5),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: C.brown,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: CircleBorder(),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.cocoa,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.cream,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
  );
}

/// Soft white rounded input.
InputDecoration deco(String hint, {IconData? icon, Widget? suffix}) {
  final none = OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: C.muted, fontWeight: FontWeight.w600),
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    prefixIcon: icon == null ? null : Icon(icon, color: C.muted),
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
    border: none,
    enabledBorder: none,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: C.tan, width: 1.5),
    ),
  );
}

const bold = TextStyle(fontWeight: FontWeight.w800);
const mutedStyle = TextStyle(color: C.muted, fontWeight: FontWeight.w600);
