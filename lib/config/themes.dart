import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:flutter_highlight/themes/a11y-dark.dart';
import 'package:flutter_highlight/themes/brown-paper.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/high_contrast/high_contrast_outline.dart';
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

  static Color backgroundColor(BuildContext context) =>
      TwakeUiColors.of(context).background.defaultColor;

  static TextStyle listItemTitleStyle(BuildContext context) =>
      (Theme.of(context).extension<LinagoraTextThemeExtension>() ??
              LinagoraTextThemeExtension.material())
          .bodyMedium2
          .copyWith(color: Theme.of(context).colorScheme.onSurface);

  static TextStyle listItemSubtitleStyle(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );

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

  static ({ThemeData light, ThemeData dark}) buildThemes(
    BuildContext context,
  ) => (
    light: buildTheme(context, Brightness.light),
    dark: buildTheme(context, Brightness.dark),
  );

  static Color inlineCodeTextColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? const Color(0xFF8A4B00)
      : TwakeUiColors.of(context).warning.main;

  static Map<String, TextStyle> codeBlockTheme(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? brownPaperTheme
      : a11yDarkTheme;

  static Color codeBlockBackgroundColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light
      ? TwakeUiColors.of(context).text.primary.withValues(alpha: 0.06)
      : TwakeUiColors.dark.background.defaultColor;

  static Color _mix(Color token, double percent, Color paper) =>
      Color.alphaBlend(token.withValues(alpha: percent / 100), paper);

  /// The light colours with the text, the actions and the lines darkened.
  static final TwakeUiColors _highContrastLight = TwakeUiColors.light.copyWith(
    primary: const TwakeUiPalette(
      main: Color(0xFF0055B8),
      dark: Color(0xFF003F8A),
      light: Color(0xFFD2E9FF),
      contrastText: Colors.white,
    ),
    error: const TwakeUiStatusColor(
      main: Color(0xFFB3001B),
      contrastText: Colors.white,
    ),
    text: const TwakeUiTextColors(
      primary: Color(0xFF1A1A1C),
      secondary: Color(0xFF4A4A4F),
      disabled: Color(0xFF6B6B70),
      icon: Color(0xFF4A4A4F),
    ),
    divider: const Color(0xFF6B6B70),
    border: const TwakeUiBorderColors(main: Color(0xFF6B6B70)),
  );

  /// The dark colours on black, with the text, the actions and the lines
  /// lightened.
  static final TwakeUiColors _highContrastDark = TwakeUiColors.dark.copyWith(
    primary: TwakeUiPalette(
      main: const Color(0xFF7CC0FF),
      dark: TwakeUiColors.dark.primary.dark,
      light: TwakeUiColors.dark.primary.light,
      contrastText: Colors.black,
    ),
    error: const TwakeUiStatusColor(
      main: Color(0xFFFF8A95),
      contrastText: Colors.black,
    ),
    background: const TwakeUiBackgroundColors(
      defaultColor: Colors.black,
      paper: Color(0xFF121212),
    ),
    text: const TwakeUiTextColors(
      primary: Colors.white,
      secondary: Color(0xFFD0D0D0),
      disabled: Color(0xFF9A9A9F),
      icon: Colors.white,
    ),
    divider: const Color(0xFF9A9A9F),
    border: const TwakeUiBorderColors(main: Color(0xFF9A9A9F)),
  );

  static ({TwakeUiColors light, TwakeUiColors dark}) _tokens({
    required bool highContrast,
  }) => highContrast
      ? (light: _highContrastLight, dark: _highContrastDark)
      : (light: TwakeUiColors.light, dark: TwakeUiColors.dark);

  static ColorScheme _colorScheme(
    Brightness brightness, {
    required TwakeUiColors tw,
    required TwakeUiColors other,
  }) {
    final isLight = brightness == Brightness.light;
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

  /// The focus of a keyboard: a ring of 3 px, 2 px away from the button, so
  /// that it shows around a filled one too.
  static WidgetStateProperty<BorderSide?> _focusRing(ColorScheme scheme) =>
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: scheme.primary, width: 3, strokeAlign: 7 / 3)
            : null,
      );

  /// The theme of the app, in its high-contrast colours when the
  /// [MediaQuery] of [context] asks for them (see `ChosenHighContrast`).
  static ThemeData buildTheme(BuildContext context, Brightness brightness) {
    final isHighContrast = MediaQuery.highContrastOf(context);
    final tokens = _tokens(highContrast: isHighContrast);
    final (tw, other) = brightness == Brightness.light
        ? (tokens.light, tokens.dark)
        : (tokens.dark, tokens.light);
    final scheme = _colorScheme(brightness, tw: tw, other: other);
    final paper = tw.background.paper;
    final textTheme = LinagoraTextTheme.material();
    final labelStyle = textTheme.labelSmall?.copyWith(fontSize: 11);
    final focusRing = isHighContrast ? _focusRing(scheme) : null;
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
      adaptations: isHighContrast ? const [_SameSwitchOnApple()] : null,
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
        ).copyWith(side: focusRing),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: isHighContrast ? ButtonStyle(side: focusRing) : null,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
        ).copyWith(side: focusRing),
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
        ).copyWith(side: focusRing),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.3),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          iconSize: WidgetStateProperty.all(iconSize),
          iconColor: WidgetStateProperty.all(scheme.onSurfaceVariant),
          side: focusRing,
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
        trackOutlineColor: isHighContrast
            ? WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? scheme.primary
                    : scheme.outline,
              )
            : const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : isHighContrast
              ? scheme.outline
              : brightness == Brightness.light
              ? paper
              : tw.secondary.light,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : isHighContrast
              ? paper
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
        indicatorShape: isHighContrast
            ? StadiumBorder(side: HighContrastOutline.selection(scheme))
            : null,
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

/// `Switch.adaptive` drops the switch theme on iOS and macOS, and its own grey
/// track hardly shows: in high contrast it keeps the theme.
class _SameSwitchOnApple extends Adaptation<SwitchThemeData> {
  const _SameSwitchOnApple();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) =>
      defaultValue;
}

extension on Brightness {
  Brightness get reversed =>
      this == Brightness.dark ? Brightness.light : Brightness.dark;
}
