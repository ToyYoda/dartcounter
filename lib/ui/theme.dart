import 'package:flutter/material.dart';

/// Design "Steeldart Premium": Schwarz, Messing, Serifen-Ziffern.
class BoardColors {
  BoardColors._();

  static const black = Color(0xFF111111);
  static const blackSoft = Color(0xFF161513);
  static const surface = Color(0xFF1A1916);
  static const surfaceActive = Color(0xFF1F1D18);
  static const line = Color(0xFF2B2924);
  static const keyLine = Color(0xFF34312A);
  static const cream = Color(0xFFEDE6D6);
  static const creamDim = Color(0xFFA39C8C);
  static const red = Color(0xFFB3261E);
  static const redDark = Color(0xFF5C1A15);
  static const green = Color(0xFF1E7A46);
  static const greenDark = Color(0xFF14512F);
  static const metal = Color(0xFFA39C8C);
  static const metalDark = Color(0xFF4A463D);
  static const gold = Color(0xFFC9A24A);

  /// Schrift für Ziffern und Überschriften.
  static const numberFont = 'Fraunces';
  static const bodyFont = 'Inter';
}

class DartTheme {
  DartTheme._();

  static ThemeData build() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: BoardColors.gold,
      onPrimary: BoardColors.black,
      primaryContainer: BoardColors.greenDark,
      onPrimaryContainer: BoardColors.cream,
      secondary: BoardColors.red,
      onSecondary: Colors.white,
      secondaryContainer: BoardColors.redDark,
      onSecondaryContainer: BoardColors.cream,
      tertiary: BoardColors.gold,
      onTertiary: BoardColors.black,
      tertiaryContainer: Color(0xFF5A4517),
      onTertiaryContainer: BoardColors.cream,
      error: BoardColors.red,
      onError: Colors.white,
      surface: BoardColors.blackSoft,
      onSurface: BoardColors.cream,
      onSurfaceVariant: BoardColors.creamDim,
      outline: BoardColors.metalDark,
      outlineVariant: Color(0xFF3A3A3A),
      surfaceContainerHighest: BoardColors.surface,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: BoardColors.bodyFont,
      scaffoldBackgroundColor: BoardColors.black,
    );

    final text = base.textTheme.apply(
      bodyColor: BoardColors.cream,
      displayColor: BoardColors.cream,
    );

    return base.copyWith(
      textTheme: text.copyWith(
        displayMedium: text.displayMedium?.copyWith(
            fontFamily: BoardColors.numberFont,
            fontWeight: FontWeight.w800,
            letterSpacing: -1),
        headlineMedium: text.headlineMedium?.copyWith(
            fontFamily: BoardColors.numberFont,
            fontWeight: FontWeight.w800,
            letterSpacing: 1),
        headlineSmall: text.headlineSmall?.copyWith(
            fontFamily: BoardColors.numberFont, fontWeight: FontWeight.w600),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: BoardColors.black,
        foregroundColor: BoardColors.cream,
        elevation: 0,
        centerTitle: false,
        shape: Border(bottom: BorderSide(color: BoardColors.line, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: BoardColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: BoardColors.line),
        ),
      ),
      dividerColor: BoardColors.line,
      dividerTheme: const DividerThemeData(color: BoardColors.line),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BoardColors.gold,
          foregroundColor: BoardColors.black,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BoardColors.cream,
          side: const BorderSide(color: BoardColors.keyLine),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: BoardColors.metal),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: BoardColors.gold,
        foregroundColor: BoardColors.black,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? BoardColors.gold
                  : BoardColors.surface),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? BoardColors.black
                  : BoardColors.cream),
          side: const WidgetStatePropertyAll(
              BorderSide(color: BoardColors.keyLine)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? BoardColors.black
                : BoardColors.metal),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? BoardColors.gold
                : BoardColors.surface),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: BoardColors.surface,
        labelStyle: TextStyle(
            color: BoardColors.cream, fontWeight: FontWeight.w600),
        side: BorderSide(color: BoardColors.keyLine),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: BoardColors.redDark,
        contentTextStyle: TextStyle(color: BoardColors.cream),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: BoardColors.surface),
      listTileTheme: const ListTileThemeData(iconColor: BoardColors.metal),
    );
  }
}

/// Dunkler Hintergrund mit leichtem Lichtkegel, wie ein beleuchtetes Board.
class BoardBackground extends StatelessWidget {
  final Widget child;

  const BoardBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.6),
          radius: 1.3,
          colors: [Color(0xFF1C1A16), BoardColors.black],
        ),
      ),
      child: child,
    );
  }
}

/// Feine Messinglinie als Zierelement.
class RingStripe extends StatelessWidget {
  final double height;

  const RingStripe({super.key, this.height = 1});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height > 1 ? 1 : height,
      child: const ColoredBox(color: BoardColors.gold),
    );
  }
}
