//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/subscription_entitlement.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'restore_purchases_response.g.dart';

/// RestorePurchasesResponse
///
/// Properties:
/// * [subscription]
/// * [restored] - Purchases that give or extend Premium now.
/// * [skipped] - Purchases skipped: not valid, another Lookly account's, or recorded but giving no Premium (a refunded or ended one; the entitlement says what the account has).
@BuiltValue()
abstract class RestorePurchasesResponse implements Built<RestorePurchasesResponse, RestorePurchasesResponseBuilder> {
  @BuiltValueField(wireName: r'subscription')
  SubscriptionEntitlement get subscription;

  /// Purchases that give or extend Premium now.
  @BuiltValueField(wireName: r'restored')
  int get restored;

  /// Purchases skipped: not valid, another Lookly account's, or recorded but giving no Premium (a refunded or ended one; the entitlement says what the account has).
  @BuiltValueField(wireName: r'skipped')
  int get skipped;

  RestorePurchasesResponse._();

  factory RestorePurchasesResponse([void updates(RestorePurchasesResponseBuilder b)]) = _$RestorePurchasesResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RestorePurchasesResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RestorePurchasesResponse> get serializer => _$RestorePurchasesResponseSerializer();
}

class _$RestorePurchasesResponseSerializer implements PrimitiveSerializer<RestorePurchasesResponse> {
  @override
  final Iterable<Type> types = const [RestorePurchasesResponse, _$RestorePurchasesResponse];

  @override
  final String wireName = r'RestorePurchasesResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RestorePurchasesResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'subscription';
    yield serializers.serialize(object.subscription, specifiedType: const FullType(SubscriptionEntitlement));
    yield r'restored';
    yield serializers.serialize(object.restored, specifiedType: const FullType(int));
    yield r'skipped';
    yield serializers.serialize(object.skipped, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    RestorePurchasesResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RestorePurchasesResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'subscription':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SubscriptionEntitlement),
          ) as SubscriptionEntitlement;
          result.subscription.replace(valueDes);
          break;
        case r'restored':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.restored = valueDes;
          break;
        case r'skipped':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.skipped = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RestorePurchasesResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RestorePurchasesResponseBuilder();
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
