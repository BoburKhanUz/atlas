//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_balance.g.dart';

/// PurchaseCheckBalance
///
/// Properties:
/// * [before]
/// * [after]
@BuiltValue()
abstract class PurchaseCheckBalance implements Built<PurchaseCheckBalance, PurchaseCheckBalanceBuilder> {
  @BuiltValueField(wireName: r'before')
  int get before;

  @BuiltValueField(wireName: r'after')
  int get after;

  PurchaseCheckBalance._();

  factory PurchaseCheckBalance([void updates(PurchaseCheckBalanceBuilder b)]) = _$PurchaseCheckBalance;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckBalanceBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckBalance> get serializer => _$PurchaseCheckBalanceSerializer();
}

class _$PurchaseCheckBalanceSerializer implements PrimitiveSerializer<PurchaseCheckBalance> {
  @override
  final Iterable<Type> types = const [PurchaseCheckBalance, _$PurchaseCheckBalance];

  @override
  final String wireName = r'PurchaseCheckBalance';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckBalance object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'before';
    yield serializers.serialize(object.before, specifiedType: const FullType(int));
    yield r'after';
    yield serializers.serialize(object.after, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckBalance object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckBalanceBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'before':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.before = valueDes;
          break;
        case r'after':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.after = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckBalance deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckBalanceBuilder();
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
