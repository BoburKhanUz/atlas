//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_style.g.dart';

/// PurchaseCheckStyle
///
/// Properties:
/// * [dislikedStyle]
/// * [dislikedColor]
/// * [matches] - Uslubingizga mos.
/// * [matchedStyle] - When matches: the wardrobe's most common style, when it is the style the garment matches (its own, or one of its family) and no other style is as common. Absent when matches is false, when the garment matches only a preferred style of the profile, and from servers older than this field.
/// * [label]
@BuiltValue()
abstract class PurchaseCheckStyle implements Built<PurchaseCheckStyle, PurchaseCheckStyleBuilder> {
  @BuiltValueField(wireName: r'dislikedStyle')
  bool get dislikedStyle;

  @BuiltValueField(wireName: r'dislikedColor')
  bool get dislikedColor;

  /// Uslubingizga mos.
  @BuiltValueField(wireName: r'matches')
  bool get matches;

  /// When matches: the wardrobe's most common style, when it is the style the garment matches (its own, or one of its family) and no other style is as common. Absent when matches is false, when the garment matches only a preferred style of the profile, and from servers older than this field.
  @BuiltValueField(wireName: r'matchedStyle')
  String? get matchedStyle;

  @BuiltValueField(wireName: r'label')
  String? get label;

  PurchaseCheckStyle._();

  factory PurchaseCheckStyle([void updates(PurchaseCheckStyleBuilder b)]) = _$PurchaseCheckStyle;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckStyleBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckStyle> get serializer => _$PurchaseCheckStyleSerializer();
}

class _$PurchaseCheckStyleSerializer implements PrimitiveSerializer<PurchaseCheckStyle> {
  @override
  final Iterable<Type> types = const [PurchaseCheckStyle, _$PurchaseCheckStyle];

  @override
  final String wireName = r'PurchaseCheckStyle';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckStyle object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'dislikedStyle';
    yield serializers.serialize(object.dislikedStyle, specifiedType: const FullType(bool));
    yield r'dislikedColor';
    yield serializers.serialize(object.dislikedColor, specifiedType: const FullType(bool));
    yield r'matches';
    yield serializers.serialize(object.matches, specifiedType: const FullType(bool));
    if (object.matchedStyle != null) {
      yield r'matchedStyle';
      yield serializers.serialize(object.matchedStyle, specifiedType: const FullType(String));
    }
    yield r'label';
    yield object.label == null
        ? null
        : serializers.serialize(object.label, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckStyle object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckStyleBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'dislikedStyle':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.dislikedStyle = valueDes;
          break;
        case r'dislikedColor':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.dislikedColor = valueDes;
          break;
        case r'matches':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.matches = valueDes;
          break;
        case r'matchedStyle':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.matchedStyle = valueDes;
          break;
        case r'label':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.label = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckStyle deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckStyleBuilder();
    final serializedList = (serialized as Iterable<Object?>).toList();
    final unhandled = <Object?>[];
    _deserializeProperties(
      serializers,
      serialized,
      specifiedType: specifiedType,
      serializedList: serializedList,
      unhandled: unhandled,
      result: result,
    );
    return result.build();
  }
}
