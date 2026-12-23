//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'payment_order.g.dart';

/// PaymentOrder
///
/// Properties:
/// * [id]
/// * [plan]
/// * [provider]
/// * [amountTiyin]
/// * [state] - expired: not paid in time (Click 24 hours, Payme 12).
/// * [createdAt]
/// * [paidAt]
/// * [premiumEndsAt]
@BuiltValue()
abstract class PaymentOrder implements Built<PaymentOrder, PaymentOrderBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'plan')
  PaymentOrderPlanEnum get plan;
  // enum planEnum {  monthly,  yearly,  };

  @BuiltValueField(wireName: r'provider')
  PaymentOrderProviderEnum get provider;
  // enum providerEnum {  click,  payme,  };

  @BuiltValueField(wireName: r'amountTiyin')
  int get amountTiyin;

  /// expired: not paid in time (Click 24 hours, Payme 12).
  @BuiltValueField(wireName: r'state')
  PaymentOrderStateEnum get state;
  // enum stateEnum {  pending,  paid,  cancelled,  expired,  };

  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  @BuiltValueField(wireName: r'paidAt')
  DateTime? get paidAt;

  @BuiltValueField(wireName: r'premiumEndsAt')
  DateTime? get premiumEndsAt;

  PaymentOrder._();

  factory PaymentOrder([void updates(PaymentOrderBuilder b)]) = _$PaymentOrder;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaymentOrderBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaymentOrder> get serializer => _$PaymentOrderSerializer();
}

class _$PaymentOrderSerializer implements PrimitiveSerializer<PaymentOrder> {
  @override
  final Iterable<Type> types = const [PaymentOrder, _$PaymentOrder];

  @override
  final String wireName = r'PaymentOrder';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaymentOrder object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'plan';
    yield serializers.serialize(object.plan, specifiedType: const FullType(PaymentOrderPlanEnum));
    yield r'provider';
    yield serializers.serialize(object.provider, specifiedType: const FullType(PaymentOrderProviderEnum));
    yield r'amountTiyin';
    yield serializers.serialize(object.amountTiyin, specifiedType: const FullType(int));
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(PaymentOrderStateEnum));
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'paidAt';
    yield object.paidAt == null
        ? null
        : serializers.serialize(object.paidAt, specifiedType: const FullType.nullable(DateTime));
    yield r'premiumEndsAt';
    yield object.premiumEndsAt == null
        ? null
        : serializers.serialize(object.premiumEndsAt, specifiedType: const FullType.nullable(DateTime));
  }

  @override
  Object serialize(Serializers serializers, PaymentOrder object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaymentOrderBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'plan':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PaymentOrderPlanEnum),
          ) as PaymentOrderPlanEnum;
          result.plan = valueDes;
          break;
        case r'provider':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PaymentOrderProviderEnum),
          ) as PaymentOrderProviderEnum;
          result.provider = valueDes;
          break;
        case r'amountTiyin':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.amountTiyin = valueDes;
          break;
        case r'state':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PaymentOrderStateEnum),
          ) as PaymentOrderStateEnum;
          result.state = valueDes;
          break;
        case r'createdAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.createdAt = valueDes;
          break;
        case r'paidAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.paidAt = valueDes;
          break;
        case r'premiumEndsAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.premiumEndsAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaymentOrder deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaymentOrderBuilder();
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

class PaymentOrderPlanEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'monthly')
  static const PaymentOrderPlanEnum monthly = _$paymentOrderPlanEnum_monthly;
  @BuiltValueEnumConst(wireName: r'yearly')
  static const PaymentOrderPlanEnum yearly = _$paymentOrderPlanEnum_yearly;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PaymentOrderPlanEnum unknownDefaultOpenApi = _$paymentOrderPlanEnum_unknownDefaultOpenApi;

  static Serializer<PaymentOrderPlanEnum> get serializer => _$paymentOrderPlanEnumSerializer;

  const PaymentOrderPlanEnum._(String name) : super(name);

  static BuiltSet<PaymentOrderPlanEnum> get values => _$paymentOrderPlanEnumValues;
  static PaymentOrderPlanEnum valueOf(String name) => _$paymentOrderPlanEnumValueOf(name);
}

class PaymentOrderProviderEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'click')
  static const PaymentOrderProviderEnum click = _$paymentOrderProviderEnum_click;
  @BuiltValueEnumConst(wireName: r'payme')
  static const PaymentOrderProviderEnum payme = _$paymentOrderProviderEnum_payme;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PaymentOrderProviderEnum unknownDefaultOpenApi = _$paymentOrderProviderEnum_unknownDefaultOpenApi;

  static Serializer<PaymentOrderProviderEnum> get serializer => _$paymentOrderProviderEnumSerializer;

  const PaymentOrderProviderEnum._(String name) : super(name);

  static BuiltSet<PaymentOrderProviderEnum> get values => _$paymentOrderProviderEnumValues;
  static PaymentOrderProviderEnum valueOf(String name) => _$paymentOrderProviderEnumValueOf(name);
}

class PaymentOrderStateEnum extends EnumClass {
  /// expired: not paid in time (Click 24 hours, Payme 12).
  @BuiltValueEnumConst(wireName: r'pending')
  static const PaymentOrderStateEnum pending = _$paymentOrderStateEnum_pending;

  /// expired: not paid in time (Click 24 hours, Payme 12).
  @BuiltValueEnumConst(wireName: r'paid')
  static const PaymentOrderStateEnum paid = _$paymentOrderStateEnum_paid;

  /// expired: not paid in time (Click 24 hours, Payme 12).
  @BuiltValueEnumConst(wireName: r'cancelled')
  static const PaymentOrderStateEnum cancelled = _$paymentOrderStateEnum_cancelled;

  /// expired: not paid in time (Click 24 hours, Payme 12).
  @BuiltValueEnumConst(wireName: r'expired')
  static const PaymentOrderStateEnum expired = _$paymentOrderStateEnum_expired;

  /// expired: not paid in time (Click 24 hours, Payme 12).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const PaymentOrderStateEnum unknownDefaultOpenApi = _$paymentOrderStateEnum_unknownDefaultOpenApi;

  static Serializer<PaymentOrderStateEnum> get serializer => _$paymentOrderStateEnumSerializer;

  const PaymentOrderStateEnum._(String name) : super(name);

  static BuiltSet<PaymentOrderStateEnum> get values => _$paymentOrderStateEnumValues;
  static PaymentOrderStateEnum valueOf(String name) => _$paymentOrderStateEnumValueOf(name);
}
