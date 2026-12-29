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

  /// Google's fixed logo colors: red, blue, yellow, green.
  static const googleMark = [
    Color(0xFFEA4335),
    Color(0xFF4285F4),
    Color(0xFFFBBC05),
    Color(0xFF34A853),
  ];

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
    final base = ThemeData(colorScheme: colors);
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
        shape: shape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        dragHandleColor: colors.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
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
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        height: 62,
        elevation: 0,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.primary
                : colors.onSurfaceVariant,
            size: 22,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? colors.primary
                : colors.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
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
