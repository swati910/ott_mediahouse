import 'package:flutter/material.dart';

class AppTheme {
  static const Color _primary = Color(0xFFCD2027);

  static ChipThemeData _chipTheme({
    required Color surface,
    required Color foreground,
  }) =>
      ChipThemeData(
        backgroundColor: surface,
        selectedColor: _primary.withValues(alpha: 0.18),
        disabledColor: surface,
        labelStyle: TextStyle(color: foreground),
        secondaryLabelStyle: TextStyle(color: foreground),
        deleteIconColor: foreground.withValues(alpha: 0.7),
        checkmarkColor: _primary,
        iconTheme: IconThemeData(color: foreground.withValues(alpha: 0.8)),
        side: BorderSide(color: foreground.withValues(alpha: 0.15)),
      );

  static final ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    primaryColor: _primary,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _primary,
      brightness: Brightness.light,
      primary: _primary,
      onPrimary: Colors.white,
    ),
    scaffoldBackgroundColor: const Color(0xFFFFFFFF),
    canvasColor: const Color(0xFF000000),
    cardColor: Colors.grey[100],
    // This app uses canvasColor as its *text* colour (black here), but
    // Flutter paints chips without a colour with canvasColor as their
    // *background*, i.e. black-on-black in Light theme. Give chips the
    // card surface with readable text instead.
    chipTheme: _chipTheme(
      surface: Colors.grey[100]!,
      foreground: const Color(0xFF000000),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: _primary,
      foregroundColor: Colors.white,
      iconTheme: IconThemeData(color: Colors.white),
      actionsIconTheme: IconThemeData(color: Colors.white),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _primary,
      foregroundColor: Colors.white,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Colors.white),
    ),
  );

  static final ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    primaryColor: _primary,
    colorScheme: ColorScheme.fromSeed(
      seedColor: _primary,
      brightness: Brightness.dark,
      primary: _primary,
      onPrimary: Colors.white,
    ),
    scaffoldBackgroundColor: const Color(0xFF000000),
    canvasColor: const Color(0xFFFFFFFF),
    cardColor: Colors.grey[900],
    chipTheme: _chipTheme(
      surface: Colors.grey[900]!,
      foreground: const Color(0xFFFFFFFF),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: _primary,
      foregroundColor: Colors.white,
      iconTheme: IconThemeData(color: Colors.white),
      actionsIconTheme: IconThemeData(color: Colors.white),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _primary,
      foregroundColor: Colors.white,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Colors.white),
    ),
  );
}
