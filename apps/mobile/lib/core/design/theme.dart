import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'page_transitions.dart';
import 'palette.dart';
import 'tokens.dart';
import 'typography.dart';

/// The Lookly themes, light and dark, built from one palette each
/// ([AtlasPalette]). Component themes are set here so screens use plain
/// Material widgets and still look like Lookly.
abstract final class AtlasTheme {
  /// The Material colour scheme of [p]: Material widgets that are not
  /// themed below still take the brand colours.
  static ColorScheme schemeOf(AtlasPalette p) => ColorScheme(
    brightness: p.brightness,
    primary: p.accentFill,
    onPrimary: p.onAccent,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.accentStrong,
    secondary: p.textPrimary,
    onSecondary: p.surface,
    tertiary: p.success,
    onTertiary: p.isDark ? p.background : p.onAccent,
    error: p.error,
    onError: p.isDark ? p.background : p.surface,
    errorContainer: p.errorSoft,
    onErrorContainer: p.error,
    surface: p.surface,
    onSurface: p.textPrimary,
    onSurfaceVariant: p.textSecondary,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.background,
    surfaceContainer: p.background,
    surfaceContainerHigh: p.skeleton,
    outline: p.hairline,
    outlineVariant: p.hairline,
    shadow: p.isDark ? const Color(0x66000000) : const Color(0x14000000),
    scrim: p.isDark ? const Color(0x99000000) : const Color(0x66000000),
    surfaceTint: Colors.transparent,
    // The action of a snack bar (on the inverse of the page).
    inversePrimary: p.isDark ? AtlasColors.accent : p.onAccent,
  );

  /// Status and navigation bar icons: dark on the light look, light on the
  /// dark, over a transparent status bar.
  static SystemUiOverlayStyle overlayOf(AtlasPalette p) {
    final icons = p.isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      // iOS names the bar's background instead of its icons.
      statusBarBrightness: p.brightness,
      systemNavigationBarColor: p.background,
      systemNavigationBarIconBrightness: icons,
    );
  }

  /// The light scheme (the brand palette).
  static final colorScheme = schemeOf(AtlasPalette.light);

  static ThemeData light() => _build(AtlasPalette.light);

  static ThemeData dark() => _build(AtlasPalette.dark);

  static ThemeData _build(AtlasPalette p) {
    final text = AtlasType.textTheme(primary: p.textPrimary, secondary: p.textSecondary);
    const controlSize = Size.fromHeight(52);
    const controlShape = RoundedRectangleBorder(borderRadius: AtlasRadii.control);

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      fontFamily: AtlasType.family,
      colorScheme: schemeOf(p),
      extensions: [p],
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AtlasType.title.copyWith(color: p.textPrimary),
        systemOverlayStyle: overlayOf(p),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AtlasRadii.card,
          side: BorderSide(color: p.hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accentFill,
          foregroundColor: p.onAccent,
          disabledBackgroundColor: p.hairline,
          disabledForegroundColor: p.textSecondary,
          minimumSize: controlSize,
          shape: controlShape,
          textStyle: AtlasType.label.copyWith(fontSize: 16),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          minimumSize: const Size(kAtlasMinTouchTarget, kAtlasMinTouchTarget),
          textStyle: AtlasType.label,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.md),
        hintStyle: TextStyle(
          fontFamily: AtlasType.family,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
          color: p.textSecondary,
        ),
        labelStyle: TextStyle(fontFamily: AtlasType.family, color: p.textSecondary),
        border: OutlineInputBorder(
          borderRadius: AtlasRadii.control,
          borderSide: BorderSide(color: p.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AtlasRadii.control,
          borderSide: BorderSide(color: p.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AtlasRadii.control,
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AtlasRadii.control,
          borderSide: BorderSide(color: p.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AtlasRadii.control,
          borderSide: BorderSide(color: p.error, width: 1.5),
        ),
      ),
      // The brand violet is too dark for a cursor on the dark look.
      textSelectionTheme: p.isDark
          ? TextSelectionThemeData(
              cursorColor: p.accent,
              selectionColor: p.accent.withValues(alpha: 0.35),
              selectionHandleColor: p.accent,
            )
          : null,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.textPrimary,
        contentTextStyle: AtlasType.body.copyWith(color: p.isDark ? p.background : p.surface, fontSize: 15),
        shape: const RoundedRectangleBorder(borderRadius: AtlasRadii.field),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AtlasRadii.sheet),
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AtlasRadii.card),
        titleTextStyle: AtlasType.title.copyWith(color: p.textPrimary),
        contentTextStyle: AtlasType.bodySecondary.copyWith(color: p.textSecondary),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
        linearTrackColor: p.hairline,
        circularTrackColor: Colors.transparent,
      ),
      // An off switch on the dark look keeps a visible thumb and outline.
      switchTheme: !p.isDark
          ? null
          : SwitchThemeData(
              thumbColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected) ? p.onAccent : p.textSecondary,
              ),
              trackColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected) ? p.accentFill : p.skeleton,
              ),
              trackOutlineColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected) ? Colors.transparent : p.textSecondary,
              ),
            ),
      listTileTheme: ListTileThemeData(
        iconColor: p.textSecondary,
        textColor: p.textPrimary,
        contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md),
        minVerticalPadding: AtlasSpacing.sm,
      ),
      // Page transitions: the platform defaults (Cupertino on iOS, Material
      // on Android), a cross-fade under reduced motion on Android.
      pageTransitionsTheme: atlasPageTransitions,
    );
  }
}
