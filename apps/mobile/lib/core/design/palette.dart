import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The colours a screen paints with, for the theme in use (stage M4).
///
/// [AtlasPalette.light] is the brand palette of [AtlasColors] unchanged;
/// [AtlasPalette.dark] is its dark counterpart: desaturated violet-tinted
/// surfaces, light text, a lighter violet for text and icons, and the brand
/// violet kept on the filled and hero surfaces (white text on them).
/// Screens read it with `context.palette` (and `context.shadows`), never
/// [AtlasColors] directly, so both themes follow.
///
/// Contrast rules (tested for both palettes in
/// test/core/design/palette_test.dart): text on [background]/[surface] uses
/// [textPrimary], [ink] or [textSecondary]; [accent] is for text and icons on
/// those; [accentVivid] is the brighter violet for icons, numbers, focus
/// outlines and selection rings on those; [accentFill], [accentBright] and
/// [premium] are fills that carry [onAccent] text, never a foreground (the
/// brand violet is too dark on the dark cards).
///
/// Fixed in both themes: the photo backdrop [cutout] (StudioCutout bakes it
/// into the photo, so a tile of another colour would show a box) and what
/// sits on the violet surfaces ([onAccent], [onInkMuted], [sheen]).
@immutable
final class AtlasPalette extends ThemeExtension<AtlasPalette> {
  const AtlasPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.ink,
    required this.accent,
    required this.accentFill,
    required this.accentStrong,
    required this.accentBright,
    required this.accentVivid,
    required this.accentSoft,
    required this.onAccent,
    required this.onInkMuted,
    required this.hairline,
    required this.outline,
    required this.fieldLine,
    required this.tabFill,
    required this.chevron,
    required this.premium,
    required this.swatchRing,
    required this.skeleton,
    required this.success,
    required this.successSoft,
    required this.error,
    required this.errorSoft,
    required this.warning,
    required this.warningSoft,
    required this.scrim,
    required this.tabInactive,
    required this.lilac,
    required this.reviewBadge,
    required this.onReviewBadge,
    required this.reviewDot,
    required this.sheen,
    required this.sheenClear,
    required this.backgroundClear,
    required this.cutout,
    required this.cutoutEdge,
    required this.cutoutShadow,
    required this.shadows,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;

  /// Disabled text and icons (decorative only, not for body text).
  final Color textDisabled;

  /// Headings and strong text.
  final Color ink;

  /// Violet text, icons and outlines on [background] and [surface].
  final Color accent;

  /// A violet fill under [onAccent] text (filled controls, switch tracks,
  /// selected dots): the brand violet in both themes.
  final Color accentFill;

  /// Pressed accent; text on [accentSoft].
  final Color accentStrong;

  /// The bright end of the violet gradients (white text on it): a fill.
  final Color accentBright;

  /// The bright violet as a foreground (icons, numbers, focus outlines,
  /// selection rings): the brand's bright violet in light, the light violet
  /// [accent] in dark.
  final Color accentVivid;

  /// Selected-state fills and the tiles behind accent icons.
  final Color accentSoft;

  /// Text and icons on the violet surfaces.
  final Color onAccent;

  /// Muted text on the violet surfaces.
  final Color onInkMuted;

  /// 1 px borders and dividers.
  final Color hairline;

  /// The outline of the secondary buttons, the fields and an empty code box.
  final Color outline;

  /// The outline of the field a page is about and of a typed code box.
  final Color fieldLine;

  /// Inside the open tab's icon.
  final Color tabFill;

  /// The chevron at the end of a row.
  final Color chevron;

  /// The deep violet of the way to Premium ([onAccent] text on it).
  final Color premium;

  /// The thin ring around a colour swatch, so white shows on a light card
  /// and navy or black on a dark one.
  final Color swatchRing;

  final Color skeleton;
  final Color success;
  final Color successSoft;
  final Color error;
  final Color errorSoft;
  final Color warning;
  final Color warningSoft;

  /// Behind a dialog or a sheet.
  final Color scrim;

  /// Icons and labels of the tabs that are not open.
  final Color tabInactive;

  /// The light violet wash (the stylist card, quiet fields).
  final Color lilac;

  final Color reviewBadge;

  /// Text on [reviewBadge] (the amber stays in both looks, so does its ink).
  final Color onReviewBadge;
  final Color reviewDot;
  final Color sheen;
  final Color sheenClear;

  /// [background] fully transparent: the top of the fade above the tab bar.
  final Color backgroundClear;

  /// The backdrop of garment photos (fixed: baked into cut-out photos).
  final Color cutout;

  /// The thin edge of a garment's tile.
  final Color cutoutEdge;
  final Color cutoutShadow;

  final AtlasShadowSet shadows;

  bool get isDark => brightness == Brightness.dark;

  static const light = AtlasPalette(
    brightness: Brightness.light,
    background: AtlasColors.background,
    surface: AtlasColors.surface,
    textPrimary: AtlasColors.textPrimary,
    textSecondary: AtlasColors.textSecondary,
    textDisabled: AtlasColors.textDisabled,
    ink: AtlasColors.textPrimary,
    accent: AtlasColors.accent,
    accentFill: AtlasColors.accent,
    accentStrong: AtlasColors.accentStrong,
    accentBright: AtlasColors.accentBright,
    accentVivid: AtlasColors.accentBright,
    accentSoft: AtlasColors.accentSoft,
    onAccent: AtlasColors.onAccent,
    onInkMuted: AtlasColors.onInkMuted,
    hairline: AtlasColors.hairline,
    outline: AtlasColors.outline,
    fieldLine: AtlasColors.fieldLine,
    tabFill: AtlasColors.tabFill,
    chevron: AtlasColors.chevron,
    premium: AtlasColors.premium,
    swatchRing: AtlasColors.hairline,
    skeleton: AtlasColors.skeleton,
    success: AtlasColors.success,
    successSoft: AtlasColors.successSoft,
    error: AtlasColors.error,
    errorSoft: AtlasColors.errorSoft,
    warning: AtlasColors.warning,
    warningSoft: AtlasColors.warningSoft,
    scrim: AtlasColors.scrim,
    tabInactive: AtlasColors.tabInactive,
    lilac: AtlasColors.lilac,
    reviewBadge: AtlasColors.reviewBadge,
    onReviewBadge: AtlasColors.ink,
    reviewDot: AtlasColors.reviewDot,
    sheen: AtlasColors.sheen,
    sheenClear: AtlasColors.sheenClear,
    backgroundClear: AtlasColors.backgroundClear,
    cutout: AtlasColors.cutout,
    cutoutEdge: AtlasColors.cutoutEdge,
    cutoutShadow: AtlasColors.cutoutShadow,
    shadows: AtlasShadowSet.light,
  );

  static const dark = AtlasPalette(
    brightness: Brightness.dark,
    background: AtlasDarkColors.background,
    surface: AtlasDarkColors.surface,
    textPrimary: AtlasDarkColors.textPrimary,
    textSecondary: AtlasDarkColors.textSecondary,
    textDisabled: AtlasDarkColors.textDisabled,
    ink: AtlasDarkColors.ink,
    accent: AtlasDarkColors.accent,
    accentFill: AtlasColors.accent,
    accentStrong: AtlasDarkColors.accentStrong,
    accentBright: AtlasColors.accentBright,
    accentVivid: AtlasDarkColors.accent,
    accentSoft: AtlasDarkColors.accentSoft,
    onAccent: AtlasColors.onAccent,
    onInkMuted: AtlasColors.onInkMuted,
    hairline: AtlasDarkColors.hairline,
    outline: AtlasDarkColors.outline,
    fieldLine: AtlasDarkColors.fieldLine,
    tabFill: AtlasDarkColors.tabFill,
    chevron: AtlasDarkColors.swatchRing,
    premium: AtlasDarkColors.accentSoft,
    swatchRing: AtlasDarkColors.swatchRing,
    skeleton: AtlasDarkColors.skeleton,
    success: AtlasDarkColors.success,
    successSoft: AtlasDarkColors.successSoft,
    error: AtlasDarkColors.error,
    errorSoft: AtlasDarkColors.errorSoft,
    warning: AtlasDarkColors.warning,
    warningSoft: AtlasDarkColors.warningSoft,
    scrim: AtlasDarkColors.scrim,
    tabInactive: AtlasDarkColors.tabInactive,
    lilac: AtlasDarkColors.lilac,
    reviewBadge: AtlasColors.reviewBadge,
    onReviewBadge: AtlasColors.ink,
    reviewDot: AtlasColors.reviewDot,
    sheen: AtlasColors.sheen,
    sheenClear: AtlasColors.sheenClear,
    backgroundClear: AtlasDarkColors.backgroundClear,
    cutout: AtlasColors.cutout,
    cutoutEdge: AtlasColors.cutoutEdge,
    cutoutShadow: AtlasColors.cutoutShadow,
    shadows: AtlasShadowSet.dark,
  );

  /// The palette of [context]'s theme (light when the theme has none).
  static AtlasPalette of(BuildContext context) => Theme.of(context).extension<AtlasPalette>() ?? light;

  @override
  AtlasPalette copyWith() => this;

  /// Theme changes switch the palette at once: the colours are not
  /// interpolated (a half-way palette would break the contrast rules).
  @override
  AtlasPalette lerp(covariant AtlasPalette? other, double t) => other == null || t < 0.5 ? this : other;
}

/// The dark values that differ from the brand palette ([AtlasColors]).
/// Their contrast is tested with the light ones (palette_test.dart).
abstract final class AtlasDarkColors {
  static const background = Color(0xFF131019);
  static const surface = Color(0xFF1E1A29);
  static const textPrimary = Color(0xFFF3F0FA);
  static const textSecondary = Color(0xFFB4ADC4);
  static const textDisabled = Color(0xFF6F6982);
  static const ink = Color(0xFFEEE8FF);
  static const accent = Color(0xFFBBA3FF);
  static const accentStrong = Color(0xFFD8CBFF);
  static const accentSoft = Color(0xFF2E2550);
  static const hairline = Color(0xFF3A3550);
  static const swatchRing = Color(0xFF7D7692);
  static const skeleton = Color(0xFF2A2638);
  static const success = Color(0xFF7EE2A4);
  static const successSoft = Color(0xFF16301F);
  static const error = Color(0xFFFF9C91);
  static const errorSoft = Color(0xFF3B1D20);
  static const warning = Color(0xFFF7BE73);
  static const warningSoft = Color(0xFF3A2A15);
  static const scrim = Color(0x99000000);
  static const tabInactive = Color(0xFFA79FBF);
  static const lilac = Color(0xFF241D38);
  static const backgroundClear = Color(0x00131019);
  static const outline = Color(0xFF574F70);
  static const fieldLine = Color(0xFF7D7692);
  static const tabFill = Color(0xFF4B3A86);
}

/// The shadows of what floats over a page, per theme: in dark a violet
/// shadow would glow, so there it is a deeper neutral shade.
@immutable
final class AtlasShadowSet {
  const AtlasShadowSet({required this.floating, required this.add});

  /// Under the tab bar.
  final List<BoxShadow> floating;

  /// Under its "+".
  final List<BoxShadow> add;

  static const light = AtlasShadowSet(floating: AtlasShadows.floating, add: AtlasShadows.add);

  static const dark = AtlasShadowSet(
    floating: [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 10))],
    add: [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 10))],
  );
}

/// `context.palette` and `context.shadows`: the colours of the theme in use.
extension AtlasPaletteContext on BuildContext {
  AtlasPalette get palette => AtlasPalette.of(this);
  AtlasShadowSet get shadows => AtlasPalette.of(this).shadows;
}
