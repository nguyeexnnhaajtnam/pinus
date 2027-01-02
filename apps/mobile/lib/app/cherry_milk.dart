import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The only place brand colors are defined. Widgets read them from the theme.
///
/// `surfaceContainer` is the page background, `surface` holds content,
/// `outlineVariant` is the decorative border, and `error` marks destructive
/// actions as well as failures.
abstract final class CherryMilk {
  static const light = ColorScheme.light(
    primary: Color(0xFFB84050),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFEADBD9),
    onPrimaryContainer: Color(0xFF38272B),
    secondary: Color(0xFF38272B),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFEADBD9),
    onSecondaryContainer: Color(0xFF38272B),
    tertiary: Color(0xFF38272B),
    onTertiary: Color(0xFFFFFFFF),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFFFFFF),
    surfaceContainerHigh: Color(0xFFFFFFFF),
    surfaceContainerHighest: Color(0xFFEADBD9),
    inverseSurface: Color(0xFF38272B),
    onInverseSurface: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    onSurface: Color(0xFF38272B),
    onSurfaceVariant: Color(0xFF806B70),
    surfaceContainer: Color(0xFFFFF7F5),
    outline: Color(0xFF806B70),
    outlineVariant: Color(0xFFEADBD9),
    error: Color(0xFF8C301D),
    onError: Color(0xFFFFFFFF),
    surfaceTint: Colors.transparent,
  );

  static const dark = ColorScheme.dark(
    primary: Color(0xFFF0929D),
    onPrimary: Color(0xFF291F23),
    primaryContainer: Color(0xFF49383F),
    onPrimaryContainer: Color(0xFFFFF1EE),
    secondary: Color(0xFFFFF1EE),
    onSecondary: Color(0xFF35292E),
    secondaryContainer: Color(0xFF49383F),
    onSecondaryContainer: Color(0xFFFFF1EE),
    tertiary: Color(0xFFFFF1EE),
    onTertiary: Color(0xFF35292E),
    surfaceContainerLowest: Color(0xFF35292E),
    surfaceContainerLow: Color(0xFF35292E),
    surfaceContainerHigh: Color(0xFF35292E),
    surfaceContainerHighest: Color(0xFF49383F),
    inverseSurface: Color(0xFFFFF1EE),
    onInverseSurface: Color(0xFF35292E),
    surface: Color(0xFF35292E),
    onSurface: Color(0xFFFFF1EE),
    onSurfaceVariant: Color(0xFFBDA6AC),
    surfaceContainer: Color(0xFF291F23),
    outline: Color(0xFFBDA6AC),
    outlineVariant: Color(0xFF49383F),
    error: Color(0xFFFFB79F),
    onError: Color(0xFF291F23),
    surfaceTint: Colors.transparent,
  );

  /// The fills, labels, and borders Google and Apple allow for their buttons.
  static ({Color fill, Color text, Color border}) provider(
    BuildContext context, {
    required bool google,
  }) {
    final onDark = Theme.of(context).brightness == Brightness.dark;
    return switch ((google, onDark)) {
      (true, true) => (
        fill: Colors.white,
        text: const Color(0xFF1F1F1F),
        border: const Color(0xFF747775),
      ),
      (true, false) => (
        fill: const Color(0xFF131314),
        text: const Color(0xFFE3E3E3),
        border: const Color(0xFF8E918F),
      ),
      (false, true) => (
        fill: Colors.white,
        text: Colors.black,
        border: Colors.white,
      ),
      (false, false) => (
        fill: Colors.black,
        text: Colors.white,
        border: Colors.black,
      ),
    };
  }

  /// Rounded family of the brand headings, ASCII only.
  static const brandFont = 'PinusBrand';

  /// Text family of the whole app. Covers names and notes in Vietnamese.
  static const brandTextFont = 'PinusText';

  /// The logo's back and front shapes, and the light where they overlap.
  static const logoBack = [
    Color(0xFFF298AD),
    Color(0xFFCF6782),
    Color(0xFF933A5A),
  ];
  static const logoFront = [
    Color(0xFFC04E6E),
    Color(0xFFCB5B7A),
    Color(0xFFF79FB3),
  ];
  static const logoShared = [Color(0xFFFCC6D0), Color(0xFFF69FB1)];

  /// The tile behind a person's initial, dark enough for white text.
  static const onAvatar = Colors.white;
  static const avatarFill = [Color(0xFFC04E6E), Color(0xFF933A5A)];

  /// The map, quiet enough for photos to stand out on it.
  static MapColors map(Brightness brightness) => brightness == Brightness.dark
      ? const MapColors(
          land: Color(0xFF271B29),
          green: Color(0xFF2A2933),
          built: Color(0xFF322432),
          water: Color(0xFF120A1A),
          road: Color(0xFF473546),
          mainRoad: Color(0xFF634A5B),
          border: Color(0xFF6E5563),
          label: Color(0xFFCDB8BF),
          halo: Color(0xFF271B29),
        )
      : const MapColors(
          land: Color(0xFFFBF1EE),
          green: Color(0xFFEDEEDF),
          built: Color(0xFFF3E6E2),
          water: Color(0xFFD5E2E8),
          road: Color(0xFFFFFFFF),
          mainRoad: Color(0xFFF3D5D3),
          border: Color(0xFFC9AEB0),
          label: Color(0xFF6B565B),
          halo: Color(0xFFFBF1EE),
        );

  /// Cards on the violet or milk page.
  static Color panel(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.dark
        ? theme.colorScheme.onSurface.withValues(alpha: 0.12)
        : light.surface;
  }

  /// Behind a memory without media, and while media loads.
  static Color tile(BuildContext context) => Color.alphaBlend(
    accent(context).withValues(alpha: 0.15),
    Theme.of(context).scaffoldBackgroundColor,
  );

  /// Pink details on the authentication screens.
  static Color accent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFF78CA6)
      : light.primary;

  /// The wordmark, headline, and mail icon.
  static Color brandText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? Colors.white
      : light.onSurface;

  /// The tagline before its accented last word.
  static Color tagline(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFEFC2C9)
      : light.onSurfaceVariant;

  /// The page behind authentication screens, near-black plum in the dark theme.
  static const _authDark = Color(0xFF0E0011);

  /// The app theme with the authentication background and pill buttons.
  static ThemeData authentication(ThemeData base) {
    final isDark = base.brightness == Brightness.dark;
    final page = isDark ? _authDark : base.scaffoldBackgroundColor;
    final pill = ButtonStyle(
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: const WidgetStatePropertyAll(Size(48, 52)),
      textStyle: WidgetStatePropertyAll(
        base.textTheme.labelLarge?.copyWith(
          fontFamily: brandTextFont,
          fontSize: 17.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    );
    final border = isDark ? const Color(0xFFE9B8BC) : base.colorScheme.outline;
    OutlineInputBorder field(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: color, width: 2),
    );
    return base.copyWith(
      scaffoldBackgroundColor: page,
      appBarTheme: base.appBarTheme.copyWith(backgroundColor: page),
      dialogTheme: isDark
          ? base.dialogTheme.copyWith(
              backgroundColor: Color.alphaBlend(
                base.colorScheme.onSurface.withValues(alpha: 0.12),
                page,
              ),
            )
          : null,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(Icons.chevron_left_rounded, size: 30),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: base.colorScheme.onSurface,
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: base.colorScheme.onSurface.withValues(
          alpha: isDark ? 0.12 : 0.07,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: field(Colors.transparent),
        enabledBorder: field(Colors.transparent),
        disabledBorder: field(Colors.transparent),
        focusedBorder: field(base.colorScheme.primary),
        errorBorder: field(base.colorScheme.error),
        focusedErrorBorder: field(base.colorScheme.error),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: pill.merge(base.filledButtonTheme.style),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: pill
            .copyWith(side: WidgetStatePropertyAll(BorderSide(color: border)))
            .merge(base.outlinedButtonTheme.style),
      ),
    );
  }

  /// Overrides only the enabled foreground, so disabled buttons keep the
  /// shared disabled treatment.
  static ButtonStyle destructive(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    Color? resolve(Set<WidgetState> states) =>
        states.contains(WidgetState.disabled) ? null : color;
    return ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(resolve),
      iconColor: WidgetStateProperty.resolveWith(resolve),
      overlayColor: WidgetStatePropertyAll(color.withValues(alpha: 0.1)),
    );
  }

  static ThemeData theme(ColorScheme colors) {
    final base = ThemeData(
      colorScheme: colors,
      fontFamily: brandTextFont,
      // Material's spacing is made for Roboto and looks loose in this family.
      typography: Typography.material2021(
        platform: defaultTargetPlatform,
        colorScheme: colors,
        englishLike: Typography.englishLike2021.apply(letterSpacingFactor: 0),
      ),
    );
    final disabled = colors.onSurface.withValues(alpha: 0.38);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: colors.outline),
    );
    return base.copyWith(
      scaffoldBackgroundColor: colors.surfaceContainer,
      canvasColor: colors.surface,
      disabledColor: disabled,
      dividerColor: colors.outlineVariant,
      textTheme: base.textTheme
          .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface)
          .copyWith(
            bodySmall: base.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
            headlineSmall: base.textTheme.headlineSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.5,
            ),
            titleMedium: base.textTheme.titleMedium?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
            titleSmall: base.textTheme.titleSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
            bodyLarge: base.textTheme.bodyLarge?.copyWith(
              color: colors.onSurface,
              height: 1.45,
            ),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surfaceContainer,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: shape.copyWith(side: BorderSide(color: colors.outlineVariant)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        dragHandleColor: colors.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.outlineVariant,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.onSurfaceVariant,
        textColor: colors.onSurface,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        shape: shape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        border: border,
        enabledBorder: border,
        disabledBorder: border.copyWith(
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
        labelStyle: TextStyle(color: colors.onSurfaceVariant),
        hintStyle: TextStyle(color: colors.onSurfaceVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          disabledForegroundColor: disabled,
          disabledBackgroundColor: colors.onSurface.withValues(alpha: 0.12),
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          disabledForegroundColor: disabled,
          side: BorderSide(color: colors.outline),
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.onSurface,
          disabledForegroundColor: disabled,
          minimumSize: const Size(48, 48),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.onSurface,
        contentTextStyle: TextStyle(color: colors.surface),
        actionTextColor: colors.surface,
      ),
    );
  }
}

/// What the map's ground, roads, borders, and labels are drawn in.
class MapColors {
  const MapColors({
    required this.land,
    required this.green,
    required this.built,
    required this.water,
    required this.road,
    required this.mainRoad,
    required this.border,
    required this.label,
    required this.halo,
  });
  final Color land;
  final Color green;
  final Color built;
  final Color water;
  final Color road;
  final Color mainRoad;
  final Color border;
  final Color label;
  final Color halo;
}
