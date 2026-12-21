import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

abstract final class Yumi {
  static const ink = Color(0xFF1B3A2F);
  static const inkSoft = Color(0xFF5B7568);
  static const mint = Color(0xFF7BD8AC);
  static const mintDeep = Color(0xFF2F8C64);
  static const mintDark = Color(0xFF1D6647);
  static const mintPale = Color(0xFFE6F8EE);
  static const mist = Color(0xFFEFF9F3);
  static const mistDeep = Color(0xFFE4F5EA);
  static const paper = Color(0xFFFFFCFE);
  static const yellow = Color(0xFFFFD96B);
  static const yellowDeep = Color(0xFFF2B32E);
  static const pink = Color(0xFFFFC4D0);
  static const coral = Color(0xFFFF8B6B);
  static const sky = Color(0xFFBEE6FF);
  static const line = Color(0xFFE2ECDF);

  static const inkDark = Color(0xFFF0F8F2);
  static const night = Color(0xFF10201A);
  static const nightSurface = Color(0xFF182B22);
  static const nightHigh = Color(0xFF21382C);
  static const nightLine = Color(0xFF2E4739);

  static const radius = 26.0;
  static const radiusSmall = 18.0;
  static const pill = 999.0;

  static Color accent(Brightness brightness) =>
      brightness == Brightness.dark ? mint : mintDeep;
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
    final accent = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    ).primary;
    final surface = light
        ? Yumi.mist
        : pureBlack
        ? Colors.black
        : Yumi.night;
    return ColorScheme(
      brightness: brightness,
      primary: light ? Yumi.mintDeep : Yumi.mint,
      onPrimary: light ? Colors.white : Yumi.ink,
      primaryContainer: light ? Yumi.mintPale : const Color(0xFF22452F),
      onPrimaryContainer: light ? Yumi.mintDark : Yumi.mintPale,
      secondary: accent,
      onSecondary: light ? Colors.white : Yumi.ink,
      secondaryContainer: light ? Yumi.mintPale : const Color(0xFF22452F),
      onSecondaryContainer: light ? Yumi.mintDark : Yumi.mintPale,
      tertiary: light ? Yumi.yellowDeep : Yumi.yellow,
      onTertiary: Yumi.ink,
      tertiaryContainer: Yumi.yellow.withValues(alpha: light ? 0.55 : 0.24),
      onTertiaryContainer: light ? Yumi.ink : Yumi.yellow,
      error: const Color(0xFFE0554F),
      onError: Colors.white,
      errorContainer: const Color(0xFFFFE2DE),
      onErrorContainer: const Color(0xFF7A1A12),
      surface: surface,
      onSurface: light ? Yumi.ink : Yumi.inkDark,
      onSurfaceVariant: light ? Yumi.inkSoft : const Color(0xFFA8C2B3),
      surfaceContainerLowest: light
          ? Colors.white
          : pureBlack
          ? Colors.black
          : const Color(0xFF0B1712),
      surfaceContainerLow: light
          ? Colors.white
          : pureBlack
          ? const Color(0xFF080808)
          : const Color(0xFF14241D),
      surfaceContainer: light
          ? Colors.white
          : pureBlack
          ? const Color(0xFF0F0F0F)
          : Yumi.nightSurface,
      surfaceContainerHigh: light
          ? Colors.white
          : pureBlack
          ? const Color(0xFF171717)
          : Yumi.nightHigh,
      surfaceContainerHighest: light
          ? Yumi.mistDeep
          : pureBlack
          ? const Color(0xFF222222)
          : const Color(0xFF2A4536),
      outline: light ? const Color(0xFFA9CBB7) : const Color(0xFF3F5B4B),
      outlineVariant: light ? Yumi.line : Yumi.nightLine,
      inverseSurface: light ? Yumi.ink : Yumi.paper,
      onInverseSurface: light ? Yumi.paper : Yumi.ink,
      inversePrimary: Yumi.mint,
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
      scaffoldBackgroundColor: colors.surface,
    );
    final text = base.textTheme
        .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface)
        .copyWith(
          displayLarge: TextStyle(
            fontSize: 44,
            fontWeight: FontWeight.w900,
            height: 1.1,
            letterSpacing: -1.2,
            color: colors.onSurface,
          ),
          displayMedium: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            height: 1.12,
            letterSpacing: -1,
            color: colors.onSurface,
          ),
          headlineLarge: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            height: 1.15,
            letterSpacing: -0.8,
            color: colors.onSurface,
          ),
          headlineMedium: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1.2,
            letterSpacing: -0.6,
            color: colors.onSurface,
          ),
          headlineSmall: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            height: 1.25,
            letterSpacing: -0.3,
            color: colors.onSurface,
          ),
          titleLarge: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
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
        backgroundColor: colors.surface,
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
        linearTrackColor: colors.primaryContainer,
        circularTrackColor: colors.primaryContainer,
        linearMinHeight: 6,
        borderRadius: BorderRadius.circular(Yumi.pill),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: colors.primary,
        inactiveTrackColor: colors.primaryContainer,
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
