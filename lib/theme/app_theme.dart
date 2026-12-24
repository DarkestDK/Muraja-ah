import 'package:flutter/material.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color ink;
  final Color inkMuted;
  final Color emerald;
  final Color emeraldButton;
  final Color emeraldLight;
  final Color gold;
  final Color goldLight;
  final Color crimson;
  final Color crimsonButton;
  final Color crimsonLight;
  final Color amber;
  final Color manzilBlue;
  final Color quranPageBg;
  final Color quranText;
  final Color quranHighlightBg;
  final Color quranSurahHeaderBg;

  const AppColors({
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.ink,
    required this.inkMuted,
    required this.emerald,
    required this.emeraldButton,
    required this.emeraldLight,
    required this.gold,
    required this.goldLight,
    required this.crimson,
    required this.crimsonButton,
    required this.crimsonLight,
    required this.amber,
    required this.manzilBlue,
    required this.quranPageBg,
    required this.quranText,
    required this.quranHighlightBg,
    required this.quranSurahHeaderBg,
  });

  static const light = AppColors(
    bg: Color(0xFFFAF8F4),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF2EFE9),
    border: Color(0xFFE4DFD5),
    ink: Color(0xFF171B1C),
    inkMuted: Color(0xFF5D666A),
    emerald: Color(0xFF0F5132),
    emeraldButton: Color(0xFF0F5132),
    emeraldLight: Color(0xFFE6F4EC),
    gold: Color(0xFFB68D40),
    goldLight: Color(0xFFFBF5E8),
    crimson: Color(0xFFB91C1C),
    crimsonButton: Color(0xFFB91C1C),
    crimsonLight: Color(0xFFFEE2E2),
    amber: Color(0xFFB45309),
    manzilBlue: Color(0xFF2B6CB0),
    quranPageBg: Color(0xFFFFFFFF),
    quranText: Color(0xFF111415),
    quranHighlightBg: Color(0xFFE6F4EC),
    quranSurahHeaderBg: Color(0xFFFBF5E8),
  );

  static const dark = AppColors(
    bg: Color(0xFF0D1112),
    surface: Color(0xFF161C1E),
    surfaceMuted: Color(0xFF20282B),
    border: Color(0xFF2C363A),
    ink: Color(0xFFF2F5F4),
    inkMuted: Color(0xFFA3B0B5),
    emerald: Color(0xFF34D399),
    emeraldButton: Color(0xFF106B43),
    emeraldLight: Color(0xFF123325),
    gold: Color(0xFFE2B857),
    goldLight: Color(0xFF292212),
    crimson: Color(0xFFF87171),
    crimsonButton: Color(0xFFB91C1C),
    crimsonLight: Color(0xFF351719),
    amber: Color(0xFFFBBF24),
    manzilBlue: Color(0xFF60A5FA),
    quranPageBg: Color(0xFF121719),
    quranText: Color(0xFFF7FAF8),
    quranHighlightBg: Color(0xFF163D2C),
    quranSurahHeaderBg: Color(0xFF251F12),
  );

  static AppColors of(BuildContext context) {
    return Theme.of(context).extension<AppColors>() ?? light;
  }

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? ink,
    Color? inkMuted,
    Color? emerald,
    Color? emeraldButton,
    Color? emeraldLight,
    Color? gold,
    Color? goldLight,
    Color? crimson,
    Color? crimsonButton,
    Color? crimsonLight,
    Color? amber,
    Color? manzilBlue,
    Color? quranPageBg,
    Color? quranText,
    Color? quranHighlightBg,
    Color? quranSurahHeaderBg,
  }) {
    return AppColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      emerald: emerald ?? this.emerald,
      emeraldButton: emeraldButton ?? this.emeraldButton,
      emeraldLight: emeraldLight ?? this.emeraldLight,
      gold: gold ?? this.gold,
      goldLight: goldLight ?? this.goldLight,
      crimson: crimson ?? this.crimson,
      crimsonButton: crimsonButton ?? this.crimsonButton,
      crimsonLight: crimsonLight ?? this.crimsonLight,
      amber: amber ?? this.amber,
      manzilBlue: manzilBlue ?? this.manzilBlue,
      quranPageBg: quranPageBg ?? this.quranPageBg,
      quranText: quranText ?? this.quranText,
      quranHighlightBg: quranHighlightBg ?? this.quranHighlightBg,
      quranSurahHeaderBg: quranSurahHeaderBg ?? this.quranSurahHeaderBg,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      emerald: Color.lerp(emerald, other.emerald, t)!,
      emeraldButton: Color.lerp(emeraldButton, other.emeraldButton, t)!,
      emeraldLight: Color.lerp(emeraldLight, other.emeraldLight, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldLight: Color.lerp(goldLight, other.goldLight, t)!,
      crimson: Color.lerp(crimson, other.crimson, t)!,
      crimsonButton: Color.lerp(crimsonButton, other.crimsonButton, t)!,
      crimsonLight: Color.lerp(crimsonLight, other.crimsonLight, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      manzilBlue: Color.lerp(manzilBlue, other.manzilBlue, t)!,
      quranPageBg: Color.lerp(quranPageBg, other.quranPageBg, t)!,
      quranText: Color.lerp(quranText, other.quranText, t)!,
      quranHighlightBg: Color.lerp(quranHighlightBg, other.quranHighlightBg, t)!,
      quranSurahHeaderBg: Color.lerp(quranSurahHeaderBg, other.quranSurahHeaderBg, t)!,
    );
  }
}

class AppTheme {
  static const Color bg = Color(0xFFFAF8F4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF2EFE9);
  static const Color emerald = Color(0xFF0F5132);
  static const Color emeraldLight = Color(0xFFE6F4EC);
  static const Color gold = Color(0xFFB68D40);
  static const Color goldLight = Color(0xFFFBF5E8);
  static const Color ink = Color(0xFF171B1C);
  static const Color inkMuted = Color(0xFF5D666A);
  static const Color border = Color(0xFFE4DFD5);
  static const Color crimson = Color(0xFFB91C1C);
  static const Color crimsonLight = Color(0xFFFEE2E2);
  static const Color amber = Color(0xFFB45309);
  static const Color amberLight = Color(0xFFFEF3C7);

  static ThemeData light() => _buildTheme(
        base: ThemeData.light(useMaterial3: true),
        colors: AppColors.light,
        brightness: Brightness.light,
      );

  static ThemeData dark() => _buildTheme(
        base: ThemeData.dark(useMaterial3: true),
        colors: AppColors.dark,
        brightness: Brightness.dark,
      );

  static ThemeData _buildTheme({
    required ThemeData base,
    required AppColors colors,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    return base.copyWith(
      extensions: [colors],
      scaffoldBackgroundColor: colors.bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: colors.emerald,
        onPrimary: isDark ? const Color(0xFF062015) : Colors.white,
        secondary: colors.gold,
        onSecondary: isDark ? const Color(0xFF201807) : Colors.white,
        surface: colors.surface,
        onSurface: colors.ink,
        error: colors.crimson,
        onError: Colors.white,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bg,
        foregroundColor: colors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: colors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        titleTextStyle: TextStyle(
          color: colors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          color: colors.inkMuted,
          fontSize: 14,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: isDark ? colors.surfaceMuted : Colors.white,
        selectedColor: colors.emeraldButton,
        secondarySelectedColor: colors.emeraldButton,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        pressElevation: 0,
        side: BorderSide(color: colors.border),
        labelStyle: TextStyle(color: colors.ink, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        checkmarkColor: Colors.white,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.emeraldButton,
          foregroundColor: Colors.white,
          disabledBackgroundColor: colors.surfaceMuted,
          disabledForegroundColor: colors.inkMuted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.emerald,
          side: BorderSide(color: colors.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        labelStyle: TextStyle(color: colors.inkMuted),
        hintStyle: TextStyle(color: colors.inkMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.emerald, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.emeraldLight,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.emerald : colors.inkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.emerald : colors.inkMuted,
          );
        }),
      ),
      dividerTheme: DividerThemeData(color: colors.border, thickness: 1),
    );
  }
}
