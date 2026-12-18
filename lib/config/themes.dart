import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:flutter_highlight/themes/a11y-dark.dart';
import 'package:flutter_highlight/themes/brown-paper.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

import 'app_config.dart';

abstract class TwakeThemes {
  static const double columnWidth = 360.0;
  static const double iconSize = 24.0;

  static bool isColumnModeByWidth(double width) => width > columnWidth * 2 + 64;

  static bool isColumnMode(BuildContext context) =>
      isColumnModeByWidth(MediaQuery.sizeOf(context).width);

  static bool getDisplayNavigationRail(BuildContext context) =>
      !(GoRouterState.of(context).path?.startsWith('/settings') == true);

  static ResponsiveUtils responsive = getIt.get<ResponsiveUtils>();

  static const Duration animationDuration = Duration(milliseconds: 250);
  static const Curve animationCurve = Curves.easeInOut;

  /// Page background of the app: `background.default` of Twake UI.
  static Color backgroundColor(BuildContext context) =>
      TwakeUiColors.of(context).background.defaultColor;

  /// Title of a list row: semibold body, text colour of the theme.
  static TextStyle listItemTitleStyle(BuildContext context) =>
      (Theme.of(context).extension<LinagoraTextThemeExtension>() ??
              LinagoraTextThemeExtension.material())
          .bodyMedium2
          .copyWith(color: Theme.of(context).colorScheme.onSurface);

  /// Subtitle of a list row: body, secondary text colour of the theme.
  static TextStyle listItemSubtitleStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );

  /// Name and block colours of a mention pill (`mentionPill.ts` in Twake Space
  /// Chat): blue, or orange for a mention of the reader and `@room`.
  static ({Color name, Color block}) mentionPillColors(
    BuildContext context, {
    required bool own,
  }) {
    final tw = TwakeUiColors.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final (name, main) = own
        ? (
            isLight ? const Color(0xFF915223) : const Color(0xFFFFF8E1),
            tw.warning.main,
          )
        : (
            isLight ? const Color(0xFF0157AD) : const Color(0xFFE3F1FF),
            tw.primary.main,
          );
    return (name: name, block: main.withValues(alpha: 0.12));
  }

  /// The two themes handed to the `MaterialApp`.
  static ({ThemeData light, ThemeData dark}) buildThemes(
    BuildContext context,
  ) => (
    light: buildTheme(context, Brightness.light),
    dark: buildTheme(context, Brightness.dark),
  );

  /// Text of inline code: `warning.main` is 1.7 to 2.1:1 on a bubble in light
  /// mode, so light mode uses a darker orange (6.2:1 on a received bubble, 5.0:1
  /// on an own one). Twake Space Chat (`MessageBubble.tsx`) keeps `warning.main`.
  static Color inlineCodeTextColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? const Color(0xFF8A4B00)
      : TwakeUiColors.of(context).warning.main;

  /// Syntax colours of code blocks. Token colours must stay at 4.5:1 or more on
  /// both bubbles (checked by html_message_code_theme_test); monokai and github
  /// failed. The dark block is darker than the bubble because no bundled theme
  /// reads on the grey dark bubble.
  static Map<String, TextStyle> codeBlockTheme(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? brownPaperTheme
      : a11yDarkTheme;

  static Color codeBlockBackgroundColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? TwakeUiColors.of(context).text.primary.withValues(alpha: 0.06)
      : TwakeUiColors.dark.background.defaultColor;

  // Opaque mixes of a token over paper, as `color-mix(in srgb, X n%, paper)`
  // in Twake Space Chat. `n` is the share of the token; the highest surface is
  // the hover state layer over paper.
  static Color _mix(Color token, double percent, Color paper) =>
      Color.alphaBlend(token.withValues(alpha: percent / 100), paper);

  static ColorScheme _colorScheme(Brightness brightness, TwakeUiColors tw) {
    final isLight = brightness == Brightness.light;
    final other = isLight ? TwakeUiColors.dark : TwakeUiColors.light;
    final paper = tw.background.paper;
    return ColorScheme(
      brightness: brightness,
      primary: tw.primary.main,
      onPrimary: tw.primary.contrastText,
      primaryContainer: _mix(tw.primary.main, isLight ? 18 : 16, paper),
      onPrimaryContainer: isLight ? tw.primary.dark : tw.primary.light,
      inversePrimary: other.primary.main,
      secondary: tw.secondary.main,
      onSecondary: tw.secondary.contrastText,
      secondaryContainer: _mix(tw.primary.main, 12, paper),
      onSecondaryContainer: tw.text.primary,
      tertiary: tw.info.main,
      onTertiary: tw.info.contrastText,
      tertiaryContainer: _mix(tw.info.main, 12, paper),
      onTertiaryContainer: tw.text.primary,
      error: tw.error.main,
      onError: tw.error.contrastText,
      errorContainer: _mix(tw.error.main, 12, paper),
      onErrorContainer: tw.text.primary,
      surface: tw.background.defaultColor,
      onSurface: tw.text.primary,
      surfaceDim: tw.background.defaultColor,
      surfaceBright: paper,
      surfaceContainerLowest: paper,
      surfaceContainerLow: paper,
      surfaceContainer: paper,
      surfaceContainerHigh: paper,
      surfaceContainerHighest: Color.alphaBlend(tw.action.hover, paper),
      onSurfaceVariant: tw.text.secondary,
      outline: tw.border.main,
      outlineVariant: tw.divider,
      inverseSurface: other.background.defaultColor,
      onInverseSurface: other.text.primary,
      surfaceTint: isLight ? const Color(0xFF424244) : Colors.white,
      shadow: Colors.black,
      scrim: Colors.black,
    );
  }

  static ThemeData buildTheme(BuildContext context, Brightness brightness) {
    final tw = brightness == Brightness.light
        ? TwakeUiColors.light
        : TwakeUiColors.dark;
    final scheme = _colorScheme(brightness, tw);
    final paper = tw.background.paper;
    final textTheme = LinagoraTextTheme.material();
    final labelStyle = textTheme.labelSmall?.copyWith(fontSize: 11);
    final dialogShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
    );

    return ThemeData(
      visualDensity: VisualDensity.standard,
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      extensions: [LinagoraTextThemeExtension.material(), tw],
      scaffoldBackgroundColor: paper,
      dividerColor: scheme.outlineVariant,
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      highlightColor: tw.action.hover,
      hoverColor: tw.action.hover,
      splashColor: tw.action.selected,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        actionTextColor: scheme.inversePrimary,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(paper),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: UnderlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
        ),
        errorBorder: UnderlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        hintStyle: textTheme.bodyLarge?.merge(
          TextStyle(
            fontSize: 17,
            color: scheme.onSurfaceVariant,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        toolbarHeight: AppConfig.toolbarHeight(context),
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        backgroundColor: paper,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: brightness.reversed,
          statusBarBrightness: brightness,
          systemNavigationBarColor: paper,
          systemNavigationBarIconBrightness: brightness.reversed,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        shape: dialogShape,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.all(16),
          textStyle: const TextStyle(fontSize: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppConfig.borderRadius),
          ),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.3),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          iconSize: WidgetStateProperty.all(iconSize),
          iconColor: WidgetStateProperty.all(scheme.onSurfaceVariant),
        ),
      ),
      iconTheme: IconThemeData(size: iconSize, color: scheme.onSurface),
      listTileTheme: ListTileThemeData(
        textColor: scheme.onSurface,
        iconColor: scheme.onSurfaceVariant,
        selectedTileColor: tw.action.selected,
        selectedColor: scheme.onSurface,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: paper,
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: TextStyle(color: scheme.onSurface),
        selectedColor: scheme.secondaryContainer,
      ),
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : brightness == Brightness.light
              ? paper
              : tw.secondary.light,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : tw.action.disabled,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => labelStyle?.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        indicatorColor: tw.action.selected,
        shadowColor: Colors.black.withValues(alpha: 0.15),
        elevation: 4.0,
        overlayColor: WidgetStateColor.resolveWith((_) => Colors.transparent),
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: tw.action.selected,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: paper,
        modalBackgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: scheme.outline,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: paper,
        selectedLabelStyle: labelStyle?.copyWith(color: scheme.primary),
        unselectedLabelStyle: labelStyle?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurfaceVariant,
      ),
    );
  }
}

extension on Brightness {
  Brightness get reversed =>
      this == Brightness.dark ? Brightness.light : Brightness.dark;
}
