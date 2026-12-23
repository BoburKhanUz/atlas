import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

/// Choices offered during onboarding. Wire values are exactly the enums of
/// `ProfilePatchRequest` in docs/api/openapi.json (checked by tests); labels
/// are in the app's language (lib/l10n).

enum StyleOption {
  casual('casual'),
  smartCasual('smart_casual'),
  formal('formal'),
  sporty('sporty'),
  bohemian('bohemian'),
  minimal('minimal'),
  streetwear('streetwear'),
  classic('classic'),
  preppy('preppy');

  const StyleOption(this.wire);
  final String wire;

  /// The label in the app's language.
  String get label {
    final l = AppStrings.current;
    return switch (this) {
      casual => l.styleCasual,
      smartCasual => l.styleSmartCasual,
      formal => l.styleFormal,
      sporty => l.styleSporty,
      bohemian => l.styleBohemian,
      minimal => l.styleMinimal,
      streetwear => l.styleStreetwear,
      classic => l.styleClassic,
      preppy => l.stylePreppy,
    };
  }
}

enum ColorOption {
  white('white', Color(0xFFFFFFFF)),
  black('black', Color(0xFF111111)),
  beige('beige', Color(0xFFE8DCC4)),
  gray('gray', Color(0xFF9CA3AF)),
  navy('navy', Color(0xFF1E2A4A)),
  blue('blue', Color(0xFF2563EB)),
  lightBlue('light_blue', Color(0xFF93C5FD)),
  green('green', Color(0xFF16A34A)),
  olive('olive', Color(0xFF6B7A2E)),
  khaki('khaki', Color(0xFFBDB07A)),
  brown('brown', Color(0xFF6B4226)),
  tan('tan', Color(0xFFC8A27A)),
  red('red', Color(0xFFDC2626)),
  burgundy('burgundy', Color(0xFF7F1D2D)),
  pink('pink', Color(0xFFF9A8D4)),
  orange('orange', Color(0xFFF97316)),
  yellow('yellow', Color(0xFFFACC15)),
  purple('purple', Color(0xFF7C3AED)),
  teal('teal', Color(0xFF0F766E)),
  cream('cream', Color(0xFFF5EBD7)),
  ivory('ivory', Color(0xFFFBF8EF)),
  rust('rust', Color(0xFFB45309)),
  mustard('mustard', Color(0xFFCA9A1B));

  const ColorOption(this.wire, this.swatch);
  final String wire;
  final Color swatch;

  /// The label in the app's language.
  String get label {
    final l = AppStrings.current;
    return switch (this) {
      white => l.colorWhite,
      black => l.colorBlack,
      beige => l.colorBeige,
      gray => l.colorGray,
      navy => l.colorNavy,
      blue => l.colorBlue,
      lightBlue => l.colorLightBlue,
      green => l.colorGreen,
      olive => l.colorOlive,
      khaki => l.colorKhaki,
      brown => l.colorBrown,
      tan => l.colorTan,
      red => l.colorRed,
      burgundy => l.colorBurgundy,
      pink => l.colorPink,
      orange => l.colorOrange,
      yellow => l.colorYellow,
      purple => l.colorPurple,
      teal => l.colorTeal,
      cream => l.colorCream,
      ivory => l.colorIvory,
      rust => l.colorRust,
      mustard => l.colorMustard,
    };
  }

  /// The colour as it goes with an item's name ("oq" in "Oq futbolka",
  /// "белого цвета" in "Футболка белого цвета").
  String get ofItem {
    final l = AppStrings.current;
    return switch (this) {
      white => l.colorItemWhite,
      black => l.colorItemBlack,
      beige => l.colorItemBeige,
      gray => l.colorItemGray,
      navy => l.colorItemNavy,
      blue => l.colorItemBlue,
      lightBlue => l.colorItemLightBlue,
      green => l.colorItemGreen,
      olive => l.colorItemOlive,
      khaki => l.colorItemKhaki,
      brown => l.colorItemBrown,
      tan => l.colorItemTan,
      red => l.colorItemRed,
      burgundy => l.colorItemBurgundy,
      pink => l.colorItemPink,
      orange => l.colorItemOrange,
      yellow => l.colorItemYellow,
      purple => l.colorItemPurple,
      teal => l.colorItemTeal,
      cream => l.colorItemCream,
      ivory => l.colorItemIvory,
      rust => l.colorItemRust,
      mustard => l.colorItemMustard,
    };
  }
}

enum GenderOption {
  female('female'),
  male('male'),
  unisex('unisex'),
  other('other');

  const GenderOption(this.wire);
  final String wire;

  /// The label in the app's language.
  String get label {
    final l = AppStrings.current;
    return switch (this) {
      female => l.genderFemale,
      male => l.genderMale,
      unisex => l.genderUnisex,
      other => l.genderOther,
    };
  }
}

enum FitOption {
  slim('slim'),
  regular('regular'),
  relaxed('relaxed'),
  oversized('oversized');

  const FitOption(this.wire);
  final String wire;

  /// The label in the app's language.
  String get label {
    final l = AppStrings.current;
    return switch (this) {
      slim => l.fitSlim,
      regular => l.fitRegular,
      relaxed => l.fitRelaxed,
      oversized => l.fitOversized,
    };
  }
}
