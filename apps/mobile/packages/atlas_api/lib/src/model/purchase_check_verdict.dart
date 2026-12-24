//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/purchase_check_verdict_reason.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_verdict.g.dart';

/// The level fixed rules give the check (docs/plan/BA2.md, \"The verdict level\") and its reasons.
///
/// Properties:
/// * [level] - worth_it: Olsa arziydi; think: O‘ylab ko‘ring; skip: Shart emas.
/// * [label] - The level in words, in the request's language.
/// * [reasons] - Why, in the order the rules name them.
@BuiltValue()
abstract class PurchaseCheckVerdict implements Built<PurchaseCheckVerdict, PurchaseCheckVerdictBuilder> {
  /// worth_it: Olsa arziydi; think: O‘ylab ko‘ring; skip: Shart emas.
  @BuiltValueField(wireName: r'level')
  PurchaseCheckVerdictLevelEnum get level;
  // enum levelEnum {  worth_it,  think,  skip,  };

  /// The level in words, in the request's language.
  @BuiltValueField(wireName: r'label')
  String get label;

  /// Why, in the order the rules name them.
  @BuiltValueField(wireName: r'reasons')
  BuiltList<PurchaseCheckVerdictReason> get reasons;

  PurchaseCheckVerdict._();

  factory PurchaseCheckVerdict([void updates(PurchaseCheckVerdictBuilder b)]) = _$PurchaseCheckVerdict;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckVerdictBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckVerdict> get serializer => _$PurchaseCheckVerdictSerializer();
}

class _$PurchaseCheckVerdictSerializer implements PrimitiveSerializer<PurchaseCheckVerdict> {
  @override
  final Iterable<Type> types = const [PurchaseCheckVerdict, _$PurchaseCheckVerdict];

  @override
  final String wireName = r'PurchaseCheckVerdict';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckVerdict object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'level';
    yield serializers.serialize(object.level, specifiedType: const FullType(PurchaseCheckVerdictLevelEnum));
    yield r'label';
    yield serializers.serialize(object.label, specifiedType: const FullType(String));
    yield r'reasons';
    yield serializers.serialize(
      object.reasons,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckVerdictReason)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckVerdict object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckVerdictBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'level':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PurchaseCheckVerdictLevelEnum),
          ) as PurchaseCheckVerdictLevelEnum;
          result.level = valueDes;
          break;
        case r'label':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.label = valueDes;
          break;
        case r'reasons':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckVerdictReason)]),
          ) as BuiltList<PurchaseCheckVerdictReason>;
          result.reasons.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckVerdict deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckVerdictBuilder();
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

class PurchaseCheckVerdictLevelEnum extends EnumClass {
  /// worth_it: Olsa arziydi; think: O‘ylab ko‘ring; skip: Shart emas.
  @BuiltValueEnumConst(wireName: r'worth_it')
  static const PurchaseCheckVerdictLevelEnum worthIt = _$purchaseCheckVerdictLevelEnum_worthIt;

  /// worth_it: Olsa arziydi; think: O‘ylab ko‘ring; skip: Shart emas.
  @BuiltValueEnumConst(wireName: r'think')
  static const PurchaseCheckVerdictLevelEnum think = _$purchaseCheckVerdictLevelEnum_think;

  /// worth_it: Olsa arziydi; think: O‘ylab ko‘ring; skip: Shart emas.
  @BuiltValueEnumConst(wireName: r'skip')
  static const PurchaseCheckVerdictLevelEnum skip = _$purchaseCheckVerdictLevelEnum_skip;

  /// worth_it: Olsa arziydi; think: O‘ylab ko‘ring; skip: Shart emas.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PurchaseCheckVerdictLevelEnum unknownDefaultOpenApi =
      _$purchaseCheckVerdictLevelEnum_unknownDefaultOpenApi;

  static Serializer<PurchaseCheckVerdictLevelEnum> get serializer => _$purchaseCheckVerdictLevelEnumSerializer;

  const PurchaseCheckVerdictLevelEnum._(String name) : super(name);

  static BuiltSet<PurchaseCheckVerdictLevelEnum> get values => _$purchaseCheckVerdictLevelEnumValues;
  static PurchaseCheckVerdictLevelEnum valueOf(String name) => _$purchaseCheckVerdictLevelEnumValueOf(name);
}
