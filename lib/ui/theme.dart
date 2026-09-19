import 'package:flutter/material.dart';

/// A warm, quiet palette. Ink on paper rather than a dark glossy media app:
/// the lecture titles are the only thing meant to draw the eye.
class AppTheme {
  static const _saffron = Color(0xFFB2560D);
  static const _clay = Color(0xFF7A3B12);
  static const _cream = Color(0xFFFBF7F0);
  static const _ink = Color(0xFF23201C);
  static const _night = Color(0xFF14120F);

  static ThemeData light() => _build(
        ColorScheme.fromSeed(
          seedColor: _saffron,
          brightness: Brightness.light,
          surface: _cream,
        ).copyWith(
          primary: _clay,
          onSurface: _ink,
        ),
      );

  static ThemeData dark() => _build(
        ColorScheme.fromSeed(
          seedColor: _saffron,
          brightness: Brightness.dark,
          surface: _night,
        ).copyWith(
          primary: const Color(0xFFE9A66A),
        ),
      );

  static ThemeData _build(ColorScheme scheme) {
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final isLight = scheme.brightness == Brightness.light;
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: scheme.onSurface,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: base.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
        subtitleTextStyle: base.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.35,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: isLight
            ? Colors.white.withValues(alpha: 0.75)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.5),
        space: 1,
        thickness: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isLight ? const Color(0xFFF4EDE3) : const Color(0xFF1C1916),
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primary.withValues(alpha: isLight ? 0.14 : 0.24),
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStatePropertyAll(
          base.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: Colors.transparent,
        labelStyle: base.textTheme.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.primary.withValues(alpha: 0.18),
        thumbColor: scheme.primary,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        linearMinHeight: 4,
        color: scheme.primary,
        linearTrackColor: scheme.primary.withValues(alpha: 0.15),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    );
  }
}

/// Shared spacing so screens stay visually consistent.
class Gaps {
  static const xs = SizedBox(height: 4);
  static const s = SizedBox(height: 8);
  static const m = SizedBox(height: 16);
  static const l = SizedBox(height: 24);
  static const xl = SizedBox(height: 36);
  static const wS = SizedBox(width: 8);
  static const wM = SizedBox(width: 16);
}

const kScreenPadding = EdgeInsets.symmetric(horizontal: 16);
