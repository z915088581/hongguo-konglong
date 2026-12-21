import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

/// YUMI MUSIC 高质版色板：暖奶油纸张底 + 深森林绿墨色 + 苔绿主色 + 柠檬绿点缀。
abstract final class Yumi {
  static const ink = Color(0xFF1F2B21);
  static const inkSoft = Color(0xFF6A7262);
  static const moss = Color(0xFF2F5137);
  static const mossDeep = Color(0xFF24422C);
  static const teal = Color(0xFF2F7468);
  static const lime = Color(0xFFE6FF66);
  static const limeDeep = Color(0xFFC9E458);
  static const cream = Color(0xFFF3F0E4);
  static const pearl = Color(0xFFFBF8EF);

  static const mint = Color(0xFF9BD9BC);
  static const mintDeep = Color(0xFF2F7468);
  static const mintDark = Color(0xFF1E3A2C);
  static const mintPale = Color(0xFFE7EBD9);
  static const mist = Color(0xFFF3F0E4);
  static const mistDeep = Color(0xFFE9E5D6);
  static const paper = Color(0xFFFBF8EF);
  static const yellow = Color(0xFFE6FF66);
  static const yellowDeep = Color(0xFFD4EF52);
  static const pink = Color(0xFFF4D9C8);
  static const coral = Color(0xFFE7A27E);
  static const sky = Color(0xFFCFE6DC);
  static const line = Color(0xFFDADCCD);

  static const inkDark = Color(0xFFF4F1E4);
  static const night = Color(0xFF121A14);
  static const nightSurface = Color(0xFF1B261E);
  static const nightHigh = Color(0xFF26362A);
  static const nightLine = Color(0xFF36483A);

  static const radius = 26.0;
  static const radiusSmall = 18.0;
  static const pill = 999.0;

  static Color accent(Brightness brightness) =>
      brightness == Brightness.dark ? lime : moss;
}

abstract final class AppTheme {
  static List<String> get cjkFontFallback {
    if (Platform.isWindows) {
      return const ['Microsoft YaHei'];
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return const ['PingFang SC', 'Hiragino Sans GB'];
    }
    if (Platform.isLinux) {
      return const [
        'Noto Sans CJK SC',
        'Source Han Sans SC',
        'WenQuanYi Micro Hei',
      ];
    }
    return const ['Noto Sans CJK SC', 'Noto Sans SC'];
  }

  /// 高质版衬线标题字体（中文宋体 / 英文 Serif）。
  static List<String> get serifFontFallback {
    if (Platform.isWindows) {
      return const ['SimSun', 'NSimSun', 'Songti SC', 'Noto Serif CJK SC'];
    }
    if (Platform.isIOS || Platform.isMacOS) {
      return const ['Songti SC', 'STSong', 'Noto Serif CJK SC'];
    }
    if (Platform.isLinux) {
      return const [
        'Noto Serif CJK SC',
        'Source Han Serif SC',
        'AR PL UMing CN',
      ];
    }
    return const [
      'Noto Serif CJK SC',
      'Noto Serif SC',
      'Source Han Serif SC',
      'serif',
    ];
  }

  static ThemeMode mode(String preference) => switch (preference) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static SystemUiOverlayStyle systemBars(Brightness brightness) {
    final icons = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      statusBarBrightness: brightness,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ColorScheme scheme(Color seed, Brightness brightness, bool pureBlack) {
    final light = brightness == Brightness.light;
    final surface = light
        ? Yumi.cream
        : pureBlack
        ? Colors.black
        : Yumi.night;
    return ColorScheme(
      brightness: brightness,
      primary: light ? Yumi.moss : Yumi.lime,
      onPrimary: light ? Yumi.paper : Yumi.ink,
      primaryContainer: light ? Yumi.moss : const Color(0xFF2C4534),
      onPrimaryContainer: light ? const Color(0xFFF0EDDC) : const Color(0xFFEDF0DC),
      secondary: light ? Yumi.teal : const Color(0xFF85CDBD),
      onSecondary: light ? Colors.white : const Color(0xFF0B1F1A),
      secondaryContainer: light ? const Color(0xFFE3E8D3) : const Color(0xFF203C34),
      onSecondaryContainer: light ? Yumi.ink : const Color(0xFFDCEEE7),
      tertiary: Yumi.lime,
      onTertiary: Yumi.ink,
      tertiaryContainer: light
          ? Yumi.lime.withValues(alpha: 0.55)
          : const Color(0xFF3B4A1E),
      onTertiaryContainer: light ? Yumi.ink : const Color(0xFFF0F7C8),
      error: light ? const Color(0xFFB3442F) : const Color(0xFFE08A7B),
      onError: Colors.white,
      errorContainer: light ? const Color(0xFFF7DFD5) : const Color(0xFF4A201A),
      onErrorContainer: light ? const Color(0xFF7A1A12) : const Color(0xFFFFDAD3),
      surface: surface,
      onSurface: light ? Yumi.ink : Yumi.inkDark,
      onSurfaceVariant: light ? Yumi.inkSoft : const Color(0xFFACAFA0),
      surfaceContainerLowest: light
          ? const Color(0xFFFFFDF7)
          : pureBlack
          ? Colors.black
          : const Color(0xFF0E1610),
      surfaceContainerLow: light
          ? const Color(0xFFFDFBF3)
          : pureBlack
          ? const Color(0xFF080808)
          : const Color(0xFF141E17),
      surfaceContainer: light
          ? Yumi.pearl
          : pureBlack
          ? const Color(0xFF0F0F0F)
          : Yumi.nightSurface,
      surfaceContainerHigh: light
          ? const Color(0xFFF8F4E8)
          : pureBlack
          ? const Color(0xFF171717)
          : Yumi.nightHigh,
      surfaceContainerHighest: light
          ? const Color(0xFFEAE5D4)
          : pureBlack
          ? const Color(0xFF222222)
          : const Color(0xFF2D4032),
      outline: light ? const Color(0xFFABB39E) : const Color(0xFF4D5F4E),
      outlineVariant: light ? Yumi.line : Yumi.nightLine,
      inverseSurface: light ? Yumi.moss : Yumi.inkDark,
      onInverseSurface: light ? Yumi.paper : Yumi.ink,
      inversePrimary: Yumi.lime,
      shadow: Colors.transparent,
      scrim: Yumi.ink,
      surfaceTint: Colors.transparent,
    );
  }

  static ThemeData build(
    Color seed,
    Brightness brightness, {
    required bool television,
    bool pureBlack = false,
  }) {
    final colors = scheme(seed, brightness, pureBlack);
    final light = brightness == Brightness.light;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colors,
      fontFamilyFallback: cjkFontFallback,
      scaffoldBackgroundColor: Colors.transparent,
    );
    final serif = base.textTheme.bodyMedium?.copyWith(
      fontFamily: 'serif',
      fontFamilyFallback: serifFontFallback,
    );
    final text = base.textTheme
        .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface)
        .copyWith(
          displayLarge: TextStyle(
            fontFamily: 'serif',
            fontFamilyFallback: serifFontFallback,
            fontSize: 46,
            fontWeight: FontWeight.w700,
            height: 1.08,
            letterSpacing: -0.8,
            color: colors.onSurface,
          ),
          displayMedium: TextStyle(
            fontFamily: 'serif',
            fontFamilyFallback: serifFontFallback,
            fontSize: 38,
            fontWeight: FontWeight.w700,
            height: 1.1,
            letterSpacing: -0.6,
            color: colors.onSurface,
          ),
          headlineLarge: serif?.copyWith(
            fontSize: 34,
            fontWeight: FontWeight.w700,
            height: 1.14,
            letterSpacing: -0.4,
            color: colors.onSurface,
          ),
          headlineMedium: serif?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.18,
            letterSpacing: -0.2,
            color: colors.onSurface,
          ),
          headlineSmall: serif?.copyWith(
            fontSize: 23,
            fontWeight: FontWeight.w700,
            height: 1.24,
            letterSpacing: 0,
            color: colors.onSurface,
          ),
          titleLarge: serif?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            height: 1.3,
            color: colors.onSurface,
          ),
          titleMedium: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.35,
            color: colors.onSurface,
          ),
          titleSmall: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            height: 1.35,
            color: colors.onSurface,
          ),
          bodyLarge: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
            height: 1.5,
            color: colors.onSurface,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1.5,
            color: colors.onSurface,
          ),
          bodySmall: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            height: 1.4,
            color: colors.onSurfaceVariant,
          ),
          labelLarge: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
            color: colors.onSurface,
          ),
          labelMedium: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
            color: colors.onSurfaceVariant,
          ),
        );
    final buttonText = TextStyle(
      fontSize: 14.5,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.2,
    );
    final theme = base.copyWith(
      textTheme: text,
      primaryTextTheme: text,
      splashColor: colors.primary.withValues(alpha: 0.08),
      highlightColor: colors.primary.withValues(alpha: 0.05),
      hoverColor: colors.primary.withValues(alpha: 0.05),
      focusColor: colors.primary.withValues(alpha: 0.14),
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1.2,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
        systemOverlayStyle: systemBars(brightness),
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Yumi.radius),
          side: BorderSide(color: colors.outlineVariant, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          disabledBackgroundColor: colors.surfaceContainerHighest,
          disabledForegroundColor: colors.onSurfaceVariant,
          elevation: 0,
          textStyle: buttonText,
          shape: const StadiumBorder(),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 26),
          backgroundColor: colors.surfaceContainer,
          foregroundColor: colors.onSurface,
          elevation: 0,
          textStyle: buttonText,
          shape: StadiumBorder(
            side: BorderSide(color: colors.outline, width: 1.8),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          foregroundColor: colors.onSurface,
          textStyle: buttonText,
          side: BorderSide(color: colors.outline, width: 1.8),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          foregroundColor: colors.primary,
          textStyle: buttonText,
          shape: const StadiumBorder(),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: colors.onSurface,
          shape: const CircleBorder(),
        ),
      ),
      iconTheme: IconThemeData(color: colors.onSurface, size: 24),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: light
            ? colors.surfaceContainer
            : colors.surfaceContainerHigh,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        hintStyle: text.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant.withValues(alpha: 0.75),
        ),
        labelStyle: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        prefixIconColor: colors.onSurfaceVariant,
        suffixIconColor: colors.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Yumi.radiusSmall),
          borderSide: BorderSide(color: colors.outlineVariant, width: 1.6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Yumi.radiusSmall),
          borderSide: BorderSide(color: colors.outlineVariant, width: 1.6),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Yumi.radiusSmall),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Yumi.radiusSmall),
          borderSide: BorderSide(color: colors.error, width: 1.8),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Yumi.radiusSmall),
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: colors.surfaceContainer,
        selectedColor: colors.primaryContainer,
        disabledColor: colors.surfaceContainerHighest,
        labelStyle: text.labelLarge?.copyWith(fontSize: 13),
        secondaryLabelStyle: text.labelLarge?.copyWith(
          fontSize: 13,
          color: colors.onPrimaryContainer,
        ),
        side: BorderSide(color: colors.outlineVariant, width: 1.5),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: colors.outlineVariant, width: 1.6),
        ),
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: light ? Yumi.ink : colors.surfaceContainerHighest,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: light ? Yumi.paper : colors.onSurface,
          fontWeight: FontWeight.w600,
        ),
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        shape: const StadiumBorder(),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colors.surfaceContainer,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: colors.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        textStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.outlineVariant, width: 1.5),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surfaceContainer),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(color: colors.outlineVariant, width: 1.5),
            ),
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: light ? Yumi.ink : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(
          color: Yumi.paper,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        waitDuration: const Duration(milliseconds: 400),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.outlineVariant,
        circularTrackColor: colors.outlineVariant,
        linearMinHeight: 6,
        borderRadius: BorderRadius.circular(Yumi.pill),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: colors.primary,
        inactiveTrackColor: colors.outlineVariant,
        thumbColor: colors.primary,
        overlayColor: colors.primary.withValues(alpha: 0.12),
        trackHeight: 6,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : colors.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primary
              : colors.surfaceContainerHighest,
        ),
        trackOutlineColor: WidgetStatePropertyAll(colors.outlineVariant),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(colors.onPrimary),
        side: BorderSide(color: colors.outline, width: 1.8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primary
              : colors.outline,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.onSurfaceVariant,
        textColor: colors.onSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Yumi.radiusSmall),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: colors.onSurface,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: colors.primary, width: 3),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(6),
        thumbColor: WidgetStatePropertyAll(
          colors.onSurfaceVariant.withValues(alpha: 0.28),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.primary,
        selectionColor: colors.primary.withValues(alpha: 0.25),
        selectionHandleColor: colors.primary,
      ),
      pageTransitionsTheme: pageTransitions(television: television),
    );
    return television ? _television(theme) : theme;
  }

  static ThemeData _television(ThemeData theme) {
    final colors = theme.colorScheme;
    final button = ButtonStyle(
      overlayColor: WidgetStateProperty.resolveWith<Color?>(
        (states) => states.contains(WidgetState.focused)
            ? colors.onSurface.withValues(alpha: 0.12)
            : null,
      ),
      minimumSize: const WidgetStatePropertyAll(Size(52, 48)),
    );
    return theme.copyWith(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      focusColor: colors.primary.withValues(alpha: 0.16),
      iconButtonTheme: IconButtonThemeData(style: button),
      filledButtonTheme: FilledButtonThemeData(style: button),
      outlinedButtonTheme: OutlinedButtonThemeData(style: button),
      textButtonTheme: TextButtonThemeData(style: button),
    );
  }
}
