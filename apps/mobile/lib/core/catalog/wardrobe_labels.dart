import 'dart:convert';

import 'package:material_ui/material_ui.dart' show Color;

import '../l10n/l10n.dart';
import '../profile/options.dart';

/// Labels, in the app's language, for the wardrobe values of the contract.
/// Values the app does not know yet (a newer backend) are shown as they are.
abstract final class WardrobeLabels {
  static AppLocalizations get _l => AppStrings.current;

  static String category(String v) => switch (v) {
    'all' => _l.wardrobeCategoryAll,
    'outerwear' => _l.wardrobeCategoryOuterwear,
    'shirt' => _l.wardrobeCategoryShirt,
    'pants' => _l.wardrobeCategoryPants,
    'dress' => _l.wardrobeCategoryDress,
    'shoes' => _l.wardrobeCategoryShoes,
    'bag' => _l.wardrobeCategoryBag,
    'accessory' => _l.wardrobeCategoryAccessory,
    _ => v,
  };

  static String subcategory(String v) => switch (v) {
    'jacket' => _l.wardrobeSubcategoryJacket,
    'blazer' => _l.wardrobeSubcategoryBlazer,
    'coat' => _l.wardrobeSubcategoryCoat,
    'windbreaker' => _l.wardrobeSubcategoryWindbreaker,
    'tshirt' => _l.wardrobeSubcategoryTshirt,
    'oxford_shirt' => _l.wardrobeSubcategoryOxfordShirt,
    'polo' => _l.wardrobeSubcategoryPolo,
    'blouse' => _l.wardrobeSubcategoryBlouse,
    'knit' => _l.wardrobeSubcategoryKnit,
    'jeans' => _l.wardrobeSubcategoryJeans,
    'chinos' => _l.wardrobeSubcategoryChinos,
    'trousers' => _l.wardrobeSubcategoryTrousers,
    'shorts' => _l.wardrobeSubcategoryShorts,
    'casual_dress' => _l.wardrobeSubcategoryCasualDress,
    'evening_dress' => _l.wardrobeSubcategoryEveningDress,
    'midi_dress' => _l.wardrobeSubcategoryMidiDress,
    'sneakers' => _l.wardrobeSubcategorySneakers,
    'loafers' => _l.wardrobeSubcategoryLoafers,
    'oxford_shoes' => _l.wardrobeSubcategoryOxfordShoes,
    'boots' => _l.wardrobeSubcategoryBoots,
    'sandals' => _l.wardrobeSubcategorySandals,
    'tote' => _l.wardrobeSubcategoryTote,
    'backpack' => _l.wardrobeSubcategoryBackpack,
    'crossbody' => _l.wardrobeSubcategoryCrossbody,
    'clutch' => _l.wardrobeSubcategoryClutch,
    'belt' => _l.wardrobeSubcategoryBelt,
    'scarf' => _l.wardrobeSubcategoryScarf,
    'hat' => _l.wardrobeSubcategoryHat,
    'watch' => _l.wardrobeSubcategoryWatch,
    'sunglasses' => _l.wardrobeSubcategorySunglasses,
    _ => v,
  };

  static String pattern(String v) => switch (v) {
    'solid' => _l.wardrobePatternSolid,
    'striped' => _l.wardrobePatternStriped,
    'checked' => _l.wardrobePatternChecked,
    'plaid' => _l.wardrobePatternPlaid,
    'floral' => _l.wardrobePatternFloral,
    'graphic' => _l.wardrobePatternGraphic,
    'color_block' => _l.wardrobePatternColorBlock,
    'denim' => _l.wardrobePatternDenim,
    _ => v,
  };

  static String material(String v) => switch (v) {
    'cotton' => _l.wardrobeMaterialCotton,
    'linen' => _l.wardrobeMaterialLinen,
    'denim' => _l.wardrobeMaterialDenim,
    'wool' => _l.wardrobeMaterialWool,
    'cashmere' => _l.wardrobeMaterialCashmere,
    'silk' => _l.wardrobeMaterialSilk,
    'polyester' => _l.wardrobeMaterialPolyester,
    'nylon' => _l.wardrobeMaterialNylon,
    'leather' => _l.wardrobeMaterialLeather,
    'suede' => _l.wardrobeMaterialSuede,
    'knit' => _l.wardrobeMaterialKnit,
    'blend' => _l.wardrobeMaterialBlend,
    _ => v,
  };

  static String sleeve(String v) => switch (v) {
    'short' => _l.wardrobeSleeveShort,
    'long' => _l.wardrobeSleeveLong,
    'sleeveless' => _l.wardrobeSleeveSleeveless,
    'three_quarter' => _l.wardrobeSleeveThreeQuarter,
    _ => v,
  };

  static String fit(String v) => switch (v) {
    'slim' => _l.wardrobeFitSlim,
    'regular' => _l.wardrobeFitRegular,
    'relaxed' => _l.wardrobeFitRelaxed,
    'oversized' => _l.wardrobeFitOversized,
    _ => v,
  };

  static String formality(String v) => switch (v) {
    'casual' => _l.wardrobeFormalityCasual,
    'smart_casual' => _l.wardrobeFormalitySmartCasual,
    'formal' => _l.wardrobeFormalityFormal,
    'black_tie' => _l.wardrobeFormalityBlackTie,
    _ => v,
  };

  static String season(String v) => switch (v) {
    'spring' => _l.wardrobeSeasonSpring,
    'summer' => _l.wardrobeSeasonSummer,
    'autumn' => _l.wardrobeSeasonAutumn,
    'winter' => _l.wardrobeSeasonWinter,
    _ => v,
  };

  /// The seasons as one line: "Bahor, kuz"; "Hamma mavsum" for all four.
  static String seasons(List<String> v) {
    if ({'spring', 'summer', 'autumn', 'winter'}.difference(v.toSet()).isEmpty) return _l.wardrobeSeasonAll;
    return [for (final (i, x) in v.indexed) i == 0 ? season(x) : season(x).toLowerCase()].join(', ');
  }

  static String gender(String v) => switch (v) {
    'male' => _l.wardrobeGenderMale,
    'female' => _l.wardrobeGenderFemale,
    'unisex' => _l.wardrobeGenderUnisex,
    _ => v,
  };

  static String style(String v) => StyleOption.values.where((o) => o.wire == v).firstOrNull?.label ?? v;
  static String color(String v) => ColorOption.values.where((o) => o.wire == v).firstOrNull?.label ?? v;

  /// The swatch of a known colour (null for values the app does not know).
  static Color? swatch(String v) => ColorOption.values.where((o) => o.wire == v).firstOrNull?.swatch;

  /// One item of a category ("Ustki kiyim", "Ko‘ylak"); null for a category
  /// the app does not know.
  static String? singular(String v) => switch (v) {
    'outerwear' => _l.wardrobeSingularOuterwear,
    'shirt' => _l.wardrobeSingularShirt,
    'pants' => _l.wardrobeSingularPants,
    'dress' => _l.wardrobeSingularDress,
    'shoes' => _l.wardrobeSingularShoes,
    'bag' => _l.wardrobeSingularBag,
    'accessory' => _l.wardrobeSingularAccessory,
    _ => null,
  };

  /// A name for one item: its main colour and type ("Oq futbolka",
  /// "To‘q ko‘k shim", "Футболка белого цвета"); the type alone when the
  /// colour is unknown.
  static String itemName({required String category, String? subcategory, Iterable<String> colors = const []}) {
    final type = subcategory != null ? WardrobeLabels.subcategory(subcategory) : singular(category) ?? category;
    final main = colors.firstOrNull;
    final known = main == null ? null : ColorOption.values.where((o) => o.wire == main).firstOrNull;
    if (known == null) return type;
    final name = _l.wardrobeItemName(known.ofItem, type.toLowerCase());
    return name.substring(0, 1).toUpperCase() + name.substring(1);
  }

  /// A `correctionLog` value as the user reads it. The server records list
  /// fields as JSON text (`["white","navy"]`) and an empty value as `''`.
  /// Values the app does not know are shown as sent.
  static String correctionValue(String field, String raw) {
    final label = _fieldValueLabels[field];
    if (label == null) return raw.isEmpty ? '—' : raw;
    final List<String> values;
    if (raw.startsWith('[')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List || decoded.any((v) => v is! String)) return raw;
        values = decoded.cast<String>();
      } on FormatException {
        return raw;
      }
    } else {
      values = [if (raw.isNotEmpty) raw];
    }
    return values.isEmpty ? '—' : values.map(label).join(', ');
  }

  static const Map<String, String Function(String)> _fieldValueLabels = {
    'category': category,
    'subcategory': subcategory,
    'colors': color,
    'pattern': pattern,
    'material': material,
    'sleeveLength': sleeve,
    'fit': fit,
    'style': style,
    'season': season,
    'gender': gender,
    'formality': formality,
  };

  /// Field names of `correctionLog` entries.
  static String field(String v) => switch (v) {
    'category' => _l.wardrobeFieldCategory,
    'subcategory' => _l.wardrobeFieldSubcategory,
    'colors' => _l.wardrobeFieldColors,
    'pattern' => _l.wardrobeFieldPattern,
    'material' => _l.wardrobeFieldMaterial,
    'sleeveLength' => _l.wardrobeFieldSleeveLength,
    'fit' => _l.wardrobeFieldFit,
    'style' => _l.wardrobeFieldStyle,
    'season' => _l.wardrobeFieldSeason,
    'gender' => _l.wardrobeFieldGender,
    'formality' => _l.wardrobeFieldFormality,
    _ => v,
  };
}
