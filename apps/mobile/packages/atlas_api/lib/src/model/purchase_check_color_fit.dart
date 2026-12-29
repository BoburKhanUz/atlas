//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_color_fit.g.dart';

/// The garment's main colour against the colour profile; fit is null when it is not judged (locked, no profile or a weak one, a garment away from the face).
///
/// Properties:
/// * [fit]
/// * [label]
/// * [locked] - The colour profile is Premium-only for the user: nothing is judged.
/// * [hasProfile] - The user has a colour profile (false also while the colour profile is switched off; otherwise the app may offer to make one).
@BuiltValue()
abstract class PurchaseCheckColorFit implements Built<PurchaseCheckColorFit, PurchaseCheckColorFitBuilder> {
  @BuiltValueField(wireName: r'fit')
  PurchaseCheckColorFitFitEnum? get fit;
  // enum fitEnum {  recommended,  neutral,  caution,  };

  @BuiltValueField(wireName: r'label')
  String? get label;

  /// The colour profile is Premium-only for the user: nothing is judged.
  @BuiltValueField(wireName: r'locked')
  bool get locked;

  /// The user has a colour profile (false also while the colour profile is switched off; otherwise the app may offer to make one).
  @BuiltValueField(wireName: r'hasProfile')
  bool get hasProfile;

  PurchaseCheckColorFit._();

  factory PurchaseCheckColorFit([void updates(PurchaseCheckColorFitBuilder b)]) = _$PurchaseCheckColorFit;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckColorFitBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckColorFit> get serializer => _$PurchaseCheckColorFitSerializer();
}

class _$PurchaseCheckColorFitSerializer implements PrimitiveSerializer<PurchaseCheckColorFit> {
  @override
  final Iterable<Type> types = const [PurchaseCheckColorFit, _$PurchaseCheckColorFit];

  @override
  final String wireName = r'PurchaseCheckColorFit';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckColorFit object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'fit';
    yield object.fit == null
        ? null
        : serializers.serialize(object.fit, specifiedType: const FullType.nullable(PurchaseCheckColorFitFitEnum));
    yield r'label';
    yield object.label == null
        ? null
        : serializers.serialize(object.label, specifiedType: const FullType.nullable(String));
    yield r'locked';
    yield serializers.serialize(object.locked, specifiedType: const FullType(bool));
    yield r'hasProfile';
    yield serializers.serialize(object.hasProfile, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckColorFit object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckColorFitBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'fit':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PurchaseCheckColorFitFitEnum),
          ) as PurchaseCheckColorFitFitEnum?;
          if (valueDes == null) continue;
          result.fit = valueDes;
          break;
        case r'label':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.label = valueDes;
          break;
        case r'locked':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.locked = valueDes;
          break;
        case r'hasProfile':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.hasProfile = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckColorFit deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckColorFitBuilder();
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

class PurchaseCheckColorFitFitEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'recommended')
  static const PurchaseCheckColorFitFitEnum recommended = _$purchaseCheckColorFitFitEnum_recommended;
  @BuiltValueEnumConst(wireName: r'neutral')
  static const PurchaseCheckColorFitFitEnum neutral = _$purchaseCheckColorFitFitEnum_neutral;
  @BuiltValueEnumConst(wireName: r'caution')
  static const PurchaseCheckColorFitFitEnum caution = _$purchaseCheckColorFitFitEnum_caution;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckColorFitFitEnum unknownDefaultOpenApi =
      _$purchaseCheckColorFitFitEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckColorFitFitEnum> get serializer => _$purchaseCheckColorFitFitEnumSerializer;

  const PurchaseCheckColorFitFitEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckColorFitFitEnum> get values => _$purchaseCheckColorFitFitEnumValues;
  static PurchaseCheckColorFitFitEnum valueOf(String name) => _$purchaseCheckColorFitFitEnumValueOf(name);
}
