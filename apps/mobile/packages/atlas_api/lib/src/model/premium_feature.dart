//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'premium_feature.g.dart';

class PremiumFeature extends EnumClass {
  /// A feature the admin panel can make Premium-only (B11): the colour profile, the wardrobe balance with its tips (the plain counts stay free), a wardrobe above the free limit, the outfit calendar, the buying advisor (Xarid maslahati, docs/plan/BA2.md).
  @BuiltValueEnumConst(wireName: r'colorProfile')
  static const PremiumFeature colorProfile = _$colorProfile;

  /// A feature the admin panel can make Premium-only (B11): the colour profile, the wardrobe balance with its tips (the plain counts stay free), a wardrobe above the free limit, the outfit calendar, the buying advisor (Xarid maslahati, docs/plan/BA2.md).
  @BuiltValueEnumConst(wireName: r'wardrobeInsights')
  static const PremiumFeature wardrobeInsights = _$wardrobeInsights;

  /// A feature the admin panel can make Premium-only (B11): the colour profile, the wardrobe balance with its tips (the plain counts stay free), a wardrobe above the free limit, the outfit calendar, the buying advisor (Xarid maslahati, docs/plan/BA2.md).
  @BuiltValueEnumConst(wireName: r'unlimitedWardrobe')
  static const PremiumFeature unlimitedWardrobe = _$unlimitedWardrobe;

  /// A feature the admin panel can make Premium-only (B11): the colour profile, the wardrobe balance with its tips (the plain counts stay free), a wardrobe above the free limit, the outfit calendar, the buying advisor (Xarid maslahati, docs/plan/BA2.md).
  @BuiltValueEnumConst(wireName: r'calendar')
  static const PremiumFeature calendar = _$calendar;

  /// A feature the admin panel can make Premium-only (B11): the colour profile, the wardrobe balance with its tips (the plain counts stay free), a wardrobe above the free limit, the outfit calendar, the buying advisor (Xarid maslahati, docs/plan/BA2.md).
  @BuiltValueEnumConst(wireName: r'buyingAdvisor')
  static const PremiumFeature buyingAdvisor = _$buyingAdvisor;

  /// A feature the admin panel can make Premium-only (B11): the colour profile, the wardrobe balance with its tips (the plain counts stay free), a wardrobe above the free limit, the outfit calendar, the buying advisor (Xarid maslahati, docs/plan/BA2.md).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PremiumFeature unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<PremiumFeature> get serializer => _$premiumFeatureSerializer;

  const PremiumFeature._(String name) : super(name);

  static BuiltSet<PremiumFeature> get values => _$values;
  static PremiumFeature valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class PremiumFeatureMixin = Object with _$PremiumFeatureMixin;
