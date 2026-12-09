//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_kind.g.dart';

class WardrobeStatsKind extends EnumClass {
  /// top: a shirt or a dress; bottom: trousers or a dress
  @BuiltValueEnumConst(wireName: r'top')
  static const WardrobeStatsKind top = _$top;

  /// top: a shirt or a dress; bottom: trousers or a dress
  @BuiltValueEnumConst(wireName: r'bottom')
  static const WardrobeStatsKind bottom = _$bottom;

  /// top: a shirt or a dress; bottom: trousers or a dress
  @BuiltValueEnumConst(wireName: r'shoes')
  static const WardrobeStatsKind shoes = _$shoes;

  /// top: a shirt or a dress; bottom: trousers or a dress
  @BuiltValueEnumConst(wireName: r'outerwear')
  static const WardrobeStatsKind outerwear = _$outerwear;

  /// top: a shirt or a dress; bottom: trousers or a dress
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeStatsKind unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<WardrobeStatsKind> get serializer => _$wardrobeStatsKindSerializer;

  const WardrobeStatsKind._(String name) : super(name);

  static BuiltSet<WardrobeStatsKind> get values => _$values;
  static WardrobeStatsKind valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class WardrobeStatsKindMixin = Object with _$WardrobeStatsKindMixin;
