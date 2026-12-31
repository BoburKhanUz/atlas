import 'package:material_ui/material_ui.dart';

/// Lookly colour palette (brand specification, November 2026). This file is
/// the one source of the brand colours: `bun run brand:write` (apps/web)
/// carries them to the web palette, the icons and Android's resources.
///
/// Contrast rules (tested in test/core/design/tokens_test.dart):
/// text on [background]/[surface] uses [textPrimary] or [textSecondary];
/// text on [accent], [ink] and [success] is white.
abstract final class AtlasColors {
  /// The Premium row: its deep violet, the gem, and the words on it.
  static const premium = Color(0xFF1F1147);
  static const premiumGem = Color(0xFFFCD47A);
  static const onPremium = Color(0xFFFFFFFF);
  static const onPremiumMuted = Color(0xFFD8CFF0);

  static const background = Color(0xFFFAF9FF);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF17112B);
  static const textSecondary = Color(0xFF5D586B);
  static const accent = Color(0xFF5B21B6);
  static const success = Color(0xFF166534);

  /// Pressed / hovered accent; the dark end of the app icon.
  static const accentStrong = Color(0xFF4C1D95);

  /// The bright end of the app icon gradient (not for text backgrounds
  /// under small text).
  static const accentBright = Color(0xFF7C3AED);

  /// Selected-state fills (navigation indicator, chips).
  static const accentSoft = Color(0xFFEEE7FF);

  /// 1 px borders and dividers.
  static const hairline = Color(0xFFE5E0EF);

  /// Skeleton base colour.
  static const skeleton = Color(0xFFECE9F3);

  /// Disabled text and icons (decorative only, not for body text).
  static const textDisabled = Color(0xFFA7A2B5);

  static const error = Color(0xFFB42318);
  static const errorSoft = Color(0xFFFDECEA);
  static const warning = Color(0xFF92400E);
  static const warningSoft = Color(0xFFFEF3E2);

  /// The dashed edge of what an outfit still lacks (owner's canvas,
  /// 2026-12-30), in both themes.
  static const missingEdge = Color(0xFFC98A4B);

  /// The colours offered first when a checked garment is corrected, as the
  /// owner's canvas (2026-12-30) draws them.
  static const swatchGray = Color(0xFF8B8A92);
  static const swatchBlack = Color(0xFF17171A);
  static const swatchNavy = Color(0xFF24305C);
  static const swatchBeige = Color(0xFFC9A97C);
  static const swatchBrown = Color(0xFF6B4226);
  static const successSoft = Color(0xFFE8F8EE);

  /// Text placed on the accent colour.
  static const onAccent = Color(0xFFFFFFFF);

  /// Deep brand tone for hero cards (white text on it, see tokens_test).
  static const ink = Color(0xFF1F1147);

  /// Behind a dialog: the ink at 40%.
  static const scrim = Color(0x661F1147);

  /// The icons and labels of the tabs that are not open (grey-violet, the
  /// owner's tab bar; ≥ 4.5:1 on the bar).
  static const tabInactive = Color(0xFF655C80);

  /// Muted text on [ink].
  static const onInkMuted = Color(0xFFD8CFF0);

  /// The light violet wash of the stylist card (Home mockup).
  static const lilac = Color(0xFFF4EEFF);

  /// The "Tekshiring" badge on a garment whose analysis needs a look
  /// (the Wardrobe mockup's amber; ink text on it).
  static const reviewBadge = Color(0xFFFCD47A);

  /// The dot on an attribute the AI was unsure of (the item mockup's amber;
  /// decorative, its meaning is also spoken).
  static const reviewDot = Color(0xFFF5A524);

  /// The soft light in a corner of the violet card, and its clear edge.
  static const sheen = Color(0x29FFFFFF);
  static const sheenClear = Color(0x00FFFFFF);

  /// [background] fully transparent: the top of the fade above the tab bar.
  static const backgroundClear = Color(0x00FAF9FF);

  /// The plain background a cut-out garment photo is placed on
  /// (StudioCutout bakes it into the photo): a surface of this colour
  /// lets cut-out clothes stand on it without a visible box.
  static const cutout = Color(0xFFF7F5F1);

  /// The soft shadow StudioCutout gives a cut-out garment: the brand ink
  /// at 20 %, a neutral shade on [cutout].
  static const cutoutShadow = Color(0x331F1147);

  /// The outline of the secondary buttons, the fields and an empty code box.
  static const outline = Color(0xFFCFC7DE);

  /// The outline of the field a page is about (the phone number) and of a
  /// typed code box.
  static const fieldLine = Color(0xFFA79CBD);

  /// Inside the open tab's icon.
  static const tabFill = Color(0xFFD9C8FF);

  /// The thin edge of a garment's tile in the wardrobe.
  static const cutoutEdge = Color(0xFFEFEAE0);

  /// The chevron at the end of a row.
  static const chevron = Color(0xFF8A839C);
}

/// The only two things that float over a page: the tab bar and its "+"
/// (owner's canvas, 2026-12-30). Cards and buttons lie flat.
abstract final class AtlasShadows {
  static const floating = [BoxShadow(color: Color(0x241F1147), blurRadius: 28, offset: Offset(0, 10))];
  static const add = [BoxShadow(color: Color(0x475B21B6), blurRadius: 28, offset: Offset(0, 10))];
}

/// 4-pt spacing scale.
abstract final class AtlasSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Horizontal padding of every screen.
  static const double screen = 20;

  /// From the status bar to a page's first row, whose buttons are 48 pt to
  /// tap around the 44 pt that show.
  static const double pageTop = 18;
}

/// Home's card system (M5): every card has the same corner, inner padding
/// and gap; what sits inside a card uses [inner].
abstract final class AtlasCards {
  static const double radius = 24;
  static const double inner = 16;
  static const double padding = 16;
  static const double gap = 12;
  static const shape = BorderRadius.all(Radius.circular(radius));
}

/// Corner radii: rounded but restrained.
abstract final class AtlasRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;

  static const card = BorderRadius.all(Radius.circular(20));
  static const control = BorderRadius.all(Radius.circular(16));

  /// The square icon buttons and the small boxes.
  static const box = BorderRadius.all(Radius.circular(14));
  static const field = BorderRadius.all(Radius.circular(md));
  static const sheet = BorderRadius.vertical(top: Radius.circular(xl));
}

/// Motion. Durations collapse to zero when the platform asks for reduced
/// motion (see [AtlasMotion.of]).
abstract final class AtlasMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const curve = Curves.easeOutCubic;

  /// Whether animations should run in this context.
  static bool enabled(BuildContext context) => !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  /// [duration], or zero when the platform asks for reduced motion.
  static Duration of(BuildContext context, Duration duration) => enabled(context) ? duration : Duration.zero;
}

/// The largest text scale the app follows (the phone's setting above it is
/// capped): the main screens are built and tested for it (M4).
const double kAtlasMaxTextScale = 2.0;

/// Minimum touch target (Material and Apple HIG guidance).
const double kAtlasMinTouchTarget = 48;

/// Opacity of a control that does nothing for the moment (a request runs),
/// as the round back button and the pill dim.
const double kAtlasDisabledOpacity = 0.5;
