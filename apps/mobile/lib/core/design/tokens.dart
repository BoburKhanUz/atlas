import 'package:material_ui/material_ui.dart';

/// Lookly colour palette (brand specification, November 2026). This file is
/// the one source of the brand colours: `bun run brand:write` (apps/web)
/// carries them to the web palette, the icons and Android's resources.
///
/// Contrast rules (tested in test/core/design/tokens_test.dart):
/// text on [background]/[surface] uses [textPrimary] or [textSecondary];
/// text on [accent], [ink] and [success] is white.
abstract final class AtlasColors {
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
  static const successSoft = Color(0xFFE8F8EE);

  /// Text placed on the accent colour.
  static const onAccent = Color(0xFFFFFFFF);

  /// Warm backdrop behind clothing photos.
  static const sand = Color(0xFFF3EBDD);

  /// Deep brand tone for hero cards (white text on it, see tokens_test).
  static const ink = Color(0xFF1F1147);

  /// Behind a dialog: the ink at 40%.
  static const scrim = Color(0x661F1147);

  /// The icons and labels of the tabs that are not open (grey-violet, the
  /// owner's tab bar, 2026-12-02; ≥ 4.5:1 on the glass and the haze).
  static const tabInactive = Color(0xFF655C80);

  /// Muted text on [ink].
  static const onInkMuted = Color(0xFFD8CFF0);

  /// The light violet wash of the stylist card (Home mockup).
  static const lilac = Color(0xFFF4EEFF);

  /// The violet of Home's "today" card, also for selected pills and the
  /// add button.
  static const violetCard = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentBright],
  );

  /// The red pill of an action that cannot be undone ("Hisobni butunlay
  /// o‘chirish"); white text on both ends (tokens_test).
  static const dangerCard = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [error, Color(0xFFDC2626)],
  );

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

  /// A large icon tile on the violet backdrop (adding an item's camera and
  /// gallery cards): [accentSoft] deepening to a tint of [accentBright], so
  /// it stands out from the haze around it.
  static const iconTile = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentSoft, Color(0xFFDCCBFF)],
  );

  /// The soft greyish lavender outline of the phone number field and of the
  /// outlined button on the phone sign-in (`design/m8-phone-sign-in.jpg`).
  static const lavenderLine = Color(0xFFDCD4E9);

  /// The phone sign-in's page (`design/m8-phone-sign-in.jpg`): one even
  /// lilac-white, top to bottom.
  static const signInGround = Color(0xFFFAF7FE);

  /// The phone sign-in's quiet grey (its subtitle and the legal line):
  /// neutral, as in the mockup; 5:1 on [signInGround]. Its "yoki" keeps the
  /// shared divider's [textSecondary], as approved.
  static const signInQuiet = Color(0xFF6E6A78);

  /// The e-mail sign-in's fields on their card (`design/m5-sign-in.png`):
  /// a lavender-tinted fill, a soft lavender outline, and a muted dark violet
  /// for the name inside and the icons (8.1:1 on the fill), also the line
  /// under the title on that screen.
  static const authFieldFill = Color(0xFFF8F1FF);
  static const authFieldLine = Color(0xFFDCD1EC);
  static const authFieldText = Color(0xFF4E4560);

  /// The e-mail sign-in's main pill ("Kirish", `design/m5-sign-in.png`):
  /// bright violet at the top, deep at the bottom. White on it is 4.42:1 at
  /// the very top and 6.5:1 at the middle, behind the label: its 19 pt w800
  /// label is large text (3:1).
  static const violetPill = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFA246F7), Color(0xFF5C0EB8)],
  );

  /// Home's backdrop (the 2027 mockup): a violet haze fading to the page.
  static const homeBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFEBE1FF), Color(0xFFF5F0FF), background],
    stops: [0, 0.45, 1],
  );
}

/// Soft shadows for raised surfaces (cards that hold the main action).
abstract final class AtlasShadows {
  /// Home's bento tiles: a soft violet shadow (the 2027 mockups).
  static const tile = [
    BoxShadow(color: Color(0x105B21B6), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0A1F1147), blurRadius: 3, offset: Offset(0, 1)),
  ];

  /// The violet "today's outfit" card.
  static const glow = [BoxShadow(color: Color(0x2E5B21B6), blurRadius: 28, offset: Offset(0, 12))];

  /// The podium under today's clothes.
  static const podium = [BoxShadow(color: Color(0x141F1147), blurRadius: 10, offset: Offset(0, 4))];

  /// A small raised round (the avatars).
  static const lift = [BoxShadow(color: Color(0x295B21B6), blurRadius: 12, offset: Offset(0, 4))];

  /// The soft violet glow under the e-mail sign-in's main pill.
  static const pillGlow = [BoxShadow(color: Color(0x478B3BE8), blurRadius: 22, offset: Offset(0, 9))];

  /// The floating tab bar.
  static const floating = [BoxShadow(color: Color(0x1F5B21B6), blurRadius: 30, offset: Offset(0, 10))];

  /// A clothing thumbnail lying on another.
  static const thumbnail = [BoxShadow(color: Color(0x1A1F1147), blurRadius: 8, offset: Offset(0, 3))];

  static const card = [
    BoxShadow(color: Color(0x141F1147), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0A1F1147), blurRadius: 4, offset: Offset(0, 1)),
  ];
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
}

/// Corner radii: rounded but restrained.
/// Home's card system (M5): every card has the same corner, inner padding
/// and gap; what sits inside a card uses [inner].
abstract final class AtlasCards {
  static const double radius = 24;
  static const double inner = 16;
  static const double padding = 16;
  static const double gap = 12;
  static const shape = BorderRadius.all(Radius.circular(radius));
}

abstract final class AtlasRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;

  static const card = BorderRadius.all(Radius.circular(20));
  static const control = BorderRadius.all(Radius.circular(14));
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

/// The auth screens' top row (`AuthLogoHeader`, `AuthTitleHeader`).
abstract final class AtlasAuthHeader {
  /// The back chevron's size.
  static const double chevron = 30;
}
