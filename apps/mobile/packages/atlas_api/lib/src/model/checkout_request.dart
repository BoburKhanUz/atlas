//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'checkout_request.g.dart';

/// CheckoutRequest
///
/// Properties:
/// * [plan]
/// * [provider]
@BuiltValue()
abstract class CheckoutRequest implements Built<CheckoutRequest, CheckoutRequestBuilder> {
  @BuiltValueField(wireName: r'plan')
  CheckoutRequestPlanEnum get plan;
  // enum planEnum {  monthly,  yearly,  };

  @BuiltValueField(wireName: r'provider')
  CheckoutRequestProviderEnum get provider;
  // enum providerEnum {  click,  payme,  };

  CheckoutRequest._();

  factory CheckoutRequest([void updates(CheckoutRequestBuilder b)]) = _$CheckoutRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CheckoutRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CheckoutRequest> get serializer => _$CheckoutRequestSerializer();
}

class _$CheckoutRequestSerializer implements PrimitiveSerializer<CheckoutRequest> {
  @override
  final Iterable<Type> types = const [CheckoutRequest, _$CheckoutRequest];

  @override
  final String wireName = r'CheckoutRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CheckoutRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'plan';
    yield serializers.serialize(object.plan, specifiedType: const FullType(CheckoutRequestPlanEnum));
    yield r'provider';
    yield serializers.serialize(object.provider, specifiedType: const FullType(CheckoutRequestProviderEnum));
  }

  @override
  Object serialize(Serializers serializers, CheckoutRequest object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CheckoutRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'plan':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(CheckoutRequestPlanEnum),
          ) as CheckoutRequestPlanEnum;
          result.plan = valueDes;
          break;
        case r'provider':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(CheckoutRequestProviderEnum),
          ) as CheckoutRequestProviderEnum;
          result.provider = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CheckoutRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CheckoutRequestBuilder();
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

class CheckoutRequestPlanEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'monthly')
  static const CheckoutRequestPlanEnum monthly = _$checkoutRequestPlanEnum_monthly;
  @BuiltValueEnumConst(wireName: r'yearly')
  static const CheckoutRequestPlanEnum yearly = _$checkoutRequestPlanEnum_yearly;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const CheckoutRequestPlanEnum unknownDefaultOpenApi = _$checkoutRequestPlanEnum_unknownDefaultOpenApi;

  static Serializer<CheckoutRequestPlanEnum> get serializer => _$checkoutRequestPlanEnumSerializer;

  const CheckoutRequestPlanEnum._(String name) : super(name);

  static BuiltSet<CheckoutRequestPlanEnum> get values => _$checkoutRequestPlanEnumValues;
  static CheckoutRequestPlanEnum valueOf(String name) => _$checkoutRequestPlanEnumValueOf(name);
}

class CheckoutRequestProviderEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'click')
  static const CheckoutRequestProviderEnum click = _$checkoutRequestProviderEnum_click;
  @BuiltValueEnumConst(wireName: r'payme')
  static const CheckoutRequestProviderEnum payme = _$checkoutRequestProviderEnum_payme;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const CheckoutRequestProviderEnum unknownDefaultOpenApi = _$checkoutRequestProviderEnum_unknownDefaultOpenApi;

  static Serializer<CheckoutRequestProviderEnum> get serializer => _$checkoutRequestProviderEnumSerializer;

  const CheckoutRequestProviderEnum._(String name) : super(name);

  static BuiltSet<CheckoutRequestProviderEnum> get values => _$checkoutRequestProviderEnumValues;
  static CheckoutRequestProviderEnum valueOf(String name) => _$checkoutRequestProviderEnumValueOf(name);
}
