import 'package:flutter/material.dart';

/// MediaSplit Pro's brand theme — matches the landing page's dark palette
/// and accent gradient (mediasplitpro.rathtech.in) so the desktop app and
/// marketing site read as the same product. Visual foundation only; no
/// screen reads colors directly — every screen already goes through
/// `Theme.of(context).colorScheme`/`textTheme`, so this is the single place
/// that needs to carry the brand.
abstract final class AppTheme {
  // Brand tokens — identical hex values to landing/index.html's :root vars.
  static const _bg = Color(0xFF0B0D12);
  static const _bgElevated = Color(0xFF12151D);
  static const _surfaceHigh = Color(0xFF1A1E28);
  static const _border = Color(0xFF232733);
  static const _text = Color(0xFFEEF0F4);
  static const _textDim = Color(0xFF9AA2B1);
  static const _accent = Color(0xFF6D5BFF); // primary
  static const _accent2 = Color(0xFF33D6A6); // secondary/tertiary
  static const _error = Color(0xFFFF6B6B);

  static ThemeData get dark {
    final colorScheme = const ColorScheme.dark(
      brightness: Brightness.dark,
      primary: _accent,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFF39306E),
      onPrimaryContainer: Color(0xFFE3DEFF),
      secondary: _accent2,
      onSecondary: Color(0xFF00382A),
      secondaryContainer: Color(0xFF1E4A3C),
      onSecondaryContainer: Color(0xFFB6F3E1),
      tertiary: _accent2,
      onTertiary: Color(0xFF00382A),
      error: _error,
      onError: Colors.white,
      surface: _bgElevated,
      onSurface: _text,
      surfaceContainerHighest: _surfaceHigh,
      onSurfaceVariant: _textDim,
      outline: Color(0xFF3A3F4D),
      outlineVariant: _border,
    );

    final base = ThemeData(colorScheme: colorScheme, useMaterial3: true, brightness: Brightness.dark);

    return base.copyWith(
      scaffoldBackgroundColor: _bg,
      textTheme: base.textTheme.apply(
        bodyColor: _text,
        displayColor: _text,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: _bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _text,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          color: _text,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: _bgElevated,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _border),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: const DividerThemeData(color: _border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _surfaceHigh,
          disabledForegroundColor: _textDim,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _text,
          side: const BorderSide(color: _border),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _bgElevated,
        labelStyle: const TextStyle(color: _textDim),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _accent, width: 1.6),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: _bgElevated,
          foregroundColor: _textDim,
          selectedBackgroundColor: _accent,
          selectedForegroundColor: Colors.white,
          side: const BorderSide(color: _border),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? Colors.white : _textDim,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? _accent : _surfaceHigh,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: _accent,
        inactiveTrackColor: _surfaceHigh,
        thumbColor: _accent,
        overlayColor: Color(0x296D5BFF),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: _accent,
        linearTrackColor: _surfaceHigh,
        circularTrackColor: _surfaceHigh,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: _textDim,
        textColor: _text,
      ),
    );
  }
}
