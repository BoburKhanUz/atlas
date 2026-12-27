//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/entitlement_source.dart';
import 'package:atlas_api/src/model/subscription_state.dart';
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/subscription_plan.dart';
import 'package:atlas_api/src/model/store_products.dart';
import 'package:atlas_api/src/model/subscription_limits.dart';
import 'package:atlas_api/src/model/premium_feature.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'subscription_entitlement.g.dart';

/// The caller's Premium (B11). While paymentsEnabled is false nothing is sold to the caller and nothing is locked for them; a paid Premium and a trial already running last to their end, with Premium's limits (never below the server's own), and without either the caller is free with the server's own limits and no wardrobe limit. It names no price and no website link: the app sells only through its store.
///
/// Properties:
/// * [paymentsEnabled] - Payments are on for the caller (for everyone, or the caller is a test account while the audience is listed): show the paywall.
/// * [tier]
/// * [state]
/// * [source_]
/// * [plan]
/// * [endsAt]
/// * [autoRenew] - A store subscription that will renew by itself.
/// * [trialAvailable] - POST /api/v1/subscription/trial would start the trial now.
/// * [trialDays]
/// * [limits]
/// * [premiumLimits]
/// * [lockedFeatures] - Features the caller cannot use now (each refused with PREMIUM_REQUIRED or, for the wardrobe, WARDROBE_LIMIT_REACHED).
/// * [premiumFeatures] - Features only Premium has now; empty while payments are off.
/// * [storeAccountToken]
/// * [storeProducts]
@BuiltValue()
abstract class SubscriptionEntitlement implements Built<SubscriptionEntitlement, SubscriptionEntitlementBuilder> {
  /// Payments are on for the caller (for everyone, or the caller is a test account while the audience is listed): show the paywall.
  @BuiltValueField(wireName: r'paymentsEnabled')
  bool get paymentsEnabled;

  @BuiltValueField(wireName: r'tier')
  SubscriptionEntitlementTierEnum get tier;
  // enum tierEnum {  free,  premium,  };

  @BuiltValueField(wireName: r'state')
  SubscriptionState get state;
  // enum stateEnum {  none,  trial,  active,  expired,  refunded,  };

  @BuiltValueField(wireName: r'source')
  EntitlementSource? get source_;
  // enum source_Enum {  trial,  website,  google_play,  app_store,  };

  @BuiltValueField(wireName: r'plan')
  SubscriptionPlan? get plan;
  // enum planEnum {  trial,  monthly,  yearly,  };

  @BuiltValueField(wireName: r'endsAt')
  DateTime? get endsAt;

  /// A store subscription that will renew by itself.
  @BuiltValueField(wireName: r'autoRenew')
  bool get autoRenew;

  /// POST /api/v1/subscription/trial would start the trial now.
  @BuiltValueField(wireName: r'trialAvailable')
  bool get trialAvailable;

  @BuiltValueField(wireName: r'trialDays')
  SubscriptionEntitlementTrialDaysEnum get trialDays;
  // enum trialDaysEnum {  7,  };

  @BuiltValueField(wireName: r'limits')
  SubscriptionLimits get limits;

  @BuiltValueField(wireName: r'premiumLimits')
  SubscriptionLimits? get premiumLimits;

  /// Features the caller cannot use now (each refused with PREMIUM_REQUIRED or, for the wardrobe, WARDROBE_LIMIT_REACHED).
  @BuiltValueField(wireName: r'lockedFeatures')
  BuiltList<PremiumFeature> get lockedFeatures;

  /// Features only Premium has now; empty while payments are off.
  @BuiltValueField(wireName: r'premiumFeatures')
  BuiltList<PremiumFeature> get premiumFeatures;

  @BuiltValueField(wireName: r'storeAccountToken')
  String? get storeAccountToken;

  @BuiltValueField(wireName: r'storeProducts')
  StoreProducts get storeProducts;

  SubscriptionEntitlement._();

  factory SubscriptionEntitlement([void updates(SubscriptionEntitlementBuilder b)]) = _$SubscriptionEntitlement;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SubscriptionEntitlementBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SubscriptionEntitlement> get serializer => _$SubscriptionEntitlementSerializer();
}

class _$SubscriptionEntitlementSerializer implements PrimitiveSerializer<SubscriptionEntitlement> {
  @override
  final Iterable<Type> types = const [SubscriptionEntitlement, _$SubscriptionEntitlement];

  @override
  final String wireName = r'SubscriptionEntitlement';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SubscriptionEntitlement object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'paymentsEnabled';
    yield serializers.serialize(object.paymentsEnabled, specifiedType: const FullType(bool));
    yield r'tier';
    yield serializers.serialize(object.tier, specifiedType: const FullType(SubscriptionEntitlementTierEnum));
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(SubscriptionState));
    yield r'source';
    yield object.source_ == null
        ? null
        : serializers.serialize(object.source_, specifiedType: const FullType.nullable(EntitlementSource));
    yield r'plan';
    yield object.plan == null
        ? null
        : serializers.serialize(object.plan, specifiedType: const FullType.nullable(SubscriptionPlan));
    yield r'endsAt';
    yield object.endsAt == null
        ? null
        : serializers.serialize(object.endsAt, specifiedType: const FullType.nullable(DateTime));
    yield r'autoRenew';
    yield serializers.serialize(object.autoRenew, specifiedType: const FullType(bool));
    yield r'trialAvailable';
    yield serializers.serialize(object.trialAvailable, specifiedType: const FullType(bool));
    yield r'trialDays';
    yield serializers.serialize(object.trialDays, specifiedType: const FullType(SubscriptionEntitlementTrialDaysEnum));
    yield r'limits';
    yield serializers.serialize(object.limits, specifiedType: const FullType(SubscriptionLimits));
    yield r'premiumLimits';
    yield object.premiumLimits == null
        ? null
        : serializers.serialize(object.premiumLimits, specifiedType: const FullType.nullable(SubscriptionLimits));
    yield r'lockedFeatures';
    yield serializers.serialize(
      object.lockedFeatures,
      specifiedType: const FullType(BuiltList, [FullType(PremiumFeature)]),
    );
    yield r'premiumFeatures';
    yield serializers.serialize(
      object.premiumFeatures,
      specifiedType: const FullType(BuiltList, [FullType(PremiumFeature)]),
    );
    yield r'storeAccountToken';
    yield object.storeAccountToken == null
        ? null
        : serializers.serialize(object.storeAccountToken, specifiedType: const FullType.nullable(String));
    yield r'storeProducts';
    yield serializers.serialize(object.storeProducts, specifiedType: const FullType(StoreProducts));
  }

  @override
  Object serialize(
    Serializers serializers,
    SubscriptionEntitlement object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SubscriptionEntitlementBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'paymentsEnabled':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.paymentsEnabled = valueDes;
          break;
        case r'tier':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SubscriptionEntitlementTierEnum),
          ) as SubscriptionEntitlementTierEnum;
          result.tier = valueDes;
          break;
        case r'state':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(SubscriptionState)) as SubscriptionState;
          result.state = valueDes;
          break;
        case r'source':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(EntitlementSource),
          ) as EntitlementSource?;
          if (valueDes == null) continue;
          result.source_ = valueDes;
          break;
        case r'plan':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(SubscriptionPlan),
          ) as SubscriptionPlan?;
          if (valueDes == null) continue;
          result.plan = valueDes;
          break;
        case r'endsAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.endsAt = valueDes;
          break;
        case r'autoRenew':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.autoRenew = valueDes;
          break;
        case r'trialAvailable':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.trialAvailable = valueDes;
          break;
        case r'trialDays':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SubscriptionEntitlementTrialDaysEnum),
          ) as SubscriptionEntitlementTrialDaysEnum;
          result.trialDays = valueDes;
          break;
        case r'limits':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(SubscriptionLimits)) as SubscriptionLimits;
          result.limits.replace(valueDes);
          break;
        case r'premiumLimits':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(SubscriptionLimits),
          ) as SubscriptionLimits?;
          if (valueDes == null) continue;
          result.premiumLimits.replace(valueDes);
          break;
        case r'lockedFeatures':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PremiumFeature)]),
          ) as BuiltList<PremiumFeature>;
          result.lockedFeatures.replace(valueDes);
          break;
        case r'premiumFeatures':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PremiumFeature)]),
          ) as BuiltList<PremiumFeature>;
          result.premiumFeatures.replace(valueDes);
          break;
        case r'storeAccountToken':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.storeAccountToken = valueDes;
          break;
        case r'storeProducts':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(StoreProducts)) as StoreProducts;
          result.storeProducts.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SubscriptionEntitlement deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SubscriptionEntitlementBuilder();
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

class SubscriptionEntitlementTierEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'free')
  static const SubscriptionEntitlementTierEnum free = _$subscriptionEntitlementTierEnum_free;
  @BuiltValueEnumConst(wireName: r'premium')
  static const SubscriptionEntitlementTierEnum premium = _$subscriptionEntitlementTierEnum_premium;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SubscriptionEntitlementTierEnum unknownDefaultOpenApi =
      _$subscriptionEntitlementTierEnum_unknownDefaultOpenApi;

  static Serializer<SubscriptionEntitlementTierEnum> get serializer => _$subscriptionEntitlementTierEnumSerializer;

  const SubscriptionEntitlementTierEnum._(String name) : super(name);

  static BuiltSet<SubscriptionEntitlementTierEnum> get values => _$subscriptionEntitlementTierEnumValues;
  static SubscriptionEntitlementTierEnum valueOf(String name) => _$subscriptionEntitlementTierEnumValueOf(name);
}

class SubscriptionEntitlementTrialDaysEnum extends EnumClass {
  @BuiltValueEnumConst(wireNumber: 7)
  static const SubscriptionEntitlementTrialDaysEnum number7 = _$subscriptionEntitlementTrialDaysEnum_number7;
  @BuiltValueEnumConst(wireNumber: 11184809, fallback: true)
  static const SubscriptionEntitlementTrialDaysEnum unknownDefaultOpenApi =
      _$subscriptionEntitlementTrialDaysEnum_unknownDefaultOpenApi;

  static Serializer<SubscriptionEntitlementTrialDaysEnum> get serializer =>
      _$subscriptionEntitlementTrialDaysEnumSerializer;

  const SubscriptionEntitlementTrialDaysEnum._(String name) : super(name);

  static BuiltSet<SubscriptionEntitlementTrialDaysEnum> get values => _$subscriptionEntitlementTrialDaysEnumValues;
  static SubscriptionEntitlementTrialDaysEnum valueOf(String name) =>
      _$subscriptionEntitlementTrialDaysEnumValueOf(name);
}
