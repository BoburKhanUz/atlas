import 'package:flutter/foundation.dart';

import '../../../core/catalog/wardrobe_catalog.dart';
import 'purchase_check.dart';

/// The user's correction of a checked garment: its kind, main colour and
/// pattern. Values are the contract's wire values.
@immutable
class GarmentCorrection {
  const GarmentCorrection({
    required this.category,
    required this.subcategory,
    required this.color,
    required this.pattern,
  });

  factory GarmentCorrection.of(CheckedGarment g) => GarmentCorrection(
    category: g.category,
    subcategory: g.subcategory,
    color: g.colors.firstOrNull,
    pattern: g.pattern,
  );

  final String category;
  final String? subcategory;

  /// The main colour.
  final String? color;
  final String? pattern;

  /// A copy of the kind [subcategory], in the category it belongs to.
  GarmentCorrection withKind(String subcategory) => GarmentCorrection(
    category: WardrobeCatalog.subcategories.entries.firstWhere((e) => e.value.contains(subcategory)).key,
    subcategory: subcategory,
    color: color,
    pattern: pattern,
  );

  GarmentCorrection withColor(String color) =>
      GarmentCorrection(category: category, subcategory: subcategory, color: color, pattern: pattern);

  GarmentCorrection withPattern(String pattern) =>
      GarmentCorrection(category: category, subcategory: subcategory, color: color, pattern: pattern);

  /// The PATCH body: only what differs from [g], as contract JSON; empty
  /// when nothing does. A new main colour replaces the old one and keeps the
  /// others.
  Map<String, Object?> changesFrom(CheckedGarment g) => {
    if (category != g.category) 'category': category,
    if (subcategory != g.subcategory) 'subcategory': subcategory,
    if (color case final main? when main != g.colors.firstOrNull)
      'colors': [
        main,
        for (final c in g.colors.skip(1))
          if (c != main) c,
      ],
    if (pattern != g.pattern) 'pattern': pattern,
  };
}
