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
/// outlines and selection rings on those; [accentFill], [accentBright],
/// [violetCard], [violetPill] and [dangerCard] are fills that carry
/// [onAccent] text, never a foreground (the brand violet is too dark on the
/// dark cards).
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
    required this.swatchRing,
    required this.glassEdge,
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
    required this.cutoutShadow,
    required this.lavenderLine,
    required this.signInGround,
    required this.signInQuiet,
    required this.authFieldFill,
    required this.authFieldLine,
    required this.authFieldText,
    required this.violetCard,
    required this.dangerCard,
    required this.iconTile,
    required this.violetPill,
    required this.homeBackdrop,
    required this.shadows,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;

  /// Disabled text and icons (decorative only, not for body text).
  final Color textDisabled;

  /// Headings and strong text (the deep brand tone in light).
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

  /// The thin ring around a colour swatch, so white shows on a light card
  /// and navy or black on a dark one.
  final Color swatchRing;

  /// The bright rim of the translucent "glass" cards and buttons.
  final Color glassEdge;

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
  final Color cutoutShadow;

  final Color lavenderLine;
  final Color signInGround;
  final Color signInQuiet;
  final Color authFieldFill;
  final Color authFieldLine;
  final Color authFieldText;

  final LinearGradient violetCard;
  final LinearGradient dangerCard;
  final LinearGradient iconTile;
  final LinearGradient violetPill;
  final LinearGradient homeBackdrop;

  final AtlasShadowSet shadows;

  bool get isDark => brightness == Brightness.dark;

  static const light = AtlasPalette(
    brightness: Brightness.light,
    background: AtlasColors.background,
    surface: AtlasColors.surface,
    textPrimary: AtlasColors.textPrimary,
    textSecondary: AtlasColors.textSecondary,
    textDisabled: AtlasColors.textDisabled,
    ink: AtlasColors.ink,
    accent: AtlasColors.accent,
    accentFill: AtlasColors.accent,
    accentStrong: AtlasColors.accentStrong,
    accentBright: AtlasColors.accentBright,
    accentVivid: AtlasColors.accentBright,
    accentSoft: AtlasColors.accentSoft,
    onAccent: AtlasColors.onAccent,
    onInkMuted: AtlasColors.onInkMuted,
    hairline: AtlasColors.hairline,
    swatchRing: AtlasColors.hairline,
    glassEdge: AtlasColors.surface,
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
    cutoutShadow: AtlasColors.cutoutShadow,
    lavenderLine: AtlasColors.lavenderLine,
    signInGround: AtlasColors.signInGround,
    signInQuiet: AtlasColors.signInQuiet,
    authFieldFill: AtlasColors.authFieldFill,
    authFieldLine: AtlasColors.authFieldLine,
    authFieldText: AtlasColors.authFieldText,
    violetCard: AtlasColors.violetCard,
    dangerCard: AtlasColors.dangerCard,
    iconTile: AtlasColors.iconTile,
    violetPill: AtlasColors.violetPill,
    homeBackdrop: AtlasColors.homeBackdrop,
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
    swatchRing: AtlasDarkColors.swatchRing,
    glassEdge: AtlasDarkColors.glassEdge,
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
    cutoutShadow: AtlasColors.cutoutShadow,
    lavenderLine: AtlasDarkColors.lavenderLine,
    signInGround: AtlasDarkColors.background,
    signInQuiet: AtlasDarkColors.signInQuiet,
    authFieldFill: AtlasDarkColors.authFieldFill,
    authFieldLine: AtlasDarkColors.authFieldLine,
    authFieldText: AtlasDarkColors.authFieldText,
    violetCard: AtlasColors.violetCard,
    dangerCard: AtlasColors.dangerCard,
    iconTile: AtlasDarkColors.iconTile,
    violetPill: AtlasColors.violetPill,
    homeBackdrop: AtlasDarkColors.homeBackdrop,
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
  static const glassEdge = Color(0x1FFFFFFF);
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
  static const lavenderLine = Color(0xFF4A4362);
  static const signInQuiet = Color(0xFFABA6B5);
  static const authFieldFill = Color(0xFF241D33);
  static const authFieldLine = Color(0xFF423A58);
  static const authFieldText = Color(0xFFCFC6E2);

  static const iconTile = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentSoft, Color(0xFF3B2D6B)],
  );

  /// The violet haze at the top of a page, fading to [background].
  static const homeBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF241A3D), Color(0xFF1A1528), background],
    stops: [0, 0.45, 1],
  );
}

/// The shadows of raised surfaces, per theme. In dark a violet shadow
/// would glow, so the dark set is a deeper neutral shade (the violet glow
/// under the violet cards stays).
@immutable
final class AtlasShadowSet {
  const AtlasShadowSet({
    required this.tile,
    required this.glow,
    required this.podium,
    required this.lift,
    required this.pillGlow,
    required this.floating,
    required this.thumbnail,
    required this.card,
  });

  final List<BoxShadow> tile;
  final List<BoxShadow> glow;
  final List<BoxShadow> podium;
  final List<BoxShadow> lift;
  final List<BoxShadow> pillGlow;
  final List<BoxShadow> floating;
  final List<BoxShadow> thumbnail;
  final List<BoxShadow> card;

  static const light = AtlasShadowSet(
    tile: AtlasShadows.tile,
    glow: AtlasShadows.glow,
    podium: AtlasShadows.podium,
    lift: AtlasShadows.lift,
    pillGlow: AtlasShadows.pillGlow,
    floating: AtlasShadows.floating,
    thumbnail: AtlasShadows.thumbnail,
    card: AtlasShadows.card,
  );

  static const dark = AtlasShadowSet(
    tile: [BoxShadow(color: Color(0x47000000), blurRadius: 24, offset: Offset(0, 8))],
    glow: [BoxShadow(color: Color(0x405B21B6), blurRadius: 28, offset: Offset(0, 12))],
    podium: [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 4))],
    lift: [BoxShadow(color: Color(0x47000000), blurRadius: 12, offset: Offset(0, 4))],
    pillGlow: AtlasShadows.pillGlow,
    floating: [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 10))],
    thumbnail: [BoxShadow(color: Color(0x4D000000), blurRadius: 8, offset: Offset(0, 3))],
    card: [BoxShadow(color: Color(0x47000000), blurRadius: 24, offset: Offset(0, 8))],
  );
}

/// `context.palette` and `context.shadows`: the colours of the theme in use.
extension AtlasPaletteContext on BuildContext {
  AtlasPalette get palette => AtlasPalette.of(this);
  AtlasShadowSet get shadows => AtlasPalette.of(this).shadows;
}
