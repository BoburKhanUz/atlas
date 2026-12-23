//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/subscription_limits.dart';
import 'package:atlas_api/src/model/premium_feature.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'billing_plans_response.g.dart';

/// What the website sells (B11). Never read by the app.
///
/// Properties:
/// * [enabled]
/// * [monthlyTiyin]
/// * [yearlyTiyin]
/// * [trialDays]
/// * [premiumFeatures]
/// * [premiumLimits]
/// * [providers] - The payment ways the server is configured for; empty while payments are off.
@BuiltValue()
abstract class BillingPlansResponse implements Built<BillingPlansResponse, BillingPlansResponseBuilder> {
  @BuiltValueField(wireName: r'enabled')
  bool get enabled;

  @BuiltValueField(wireName: r'monthlyTiyin')
  int? get monthlyTiyin;

  @BuiltValueField(wireName: r'yearlyTiyin')
  int? get yearlyTiyin;

  @BuiltValueField(wireName: r'trialDays')
  BillingPlansResponseTrialDaysEnum get trialDays;
  // enum trialDaysEnum {  7,  };

  @BuiltValueField(wireName: r'premiumFeatures')
  BuiltList<PremiumFeature> get premiumFeatures;

  @BuiltValueField(wireName: r'premiumLimits')
  SubscriptionLimits? get premiumLimits;

  /// The payment ways the server is configured for; empty while payments are off.
  @BuiltValueField(wireName: r'providers')
  BuiltList<BillingPlansResponseProvidersEnum> get providers;
  // enum providersEnum {  click,  payme,  };

  BillingPlansResponse._();

  factory BillingPlansResponse([void updates(BillingPlansResponseBuilder b)]) = _$BillingPlansResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(BillingPlansResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<BillingPlansResponse> get serializer => _$BillingPlansResponseSerializer();
}

class _$BillingPlansResponseSerializer implements PrimitiveSerializer<BillingPlansResponse> {
  @override
  final Iterable<Type> types = const [BillingPlansResponse, _$BillingPlansResponse];

  @override
  final String wireName = r'BillingPlansResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    BillingPlansResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'enabled';
    yield serializers.serialize(object.enabled, specifiedType: const FullType(bool));
    yield r'monthlyTiyin';
    yield object.monthlyTiyin == null
        ? null
        : serializers.serialize(object.monthlyTiyin, specifiedType: const FullType.nullable(int));
    yield r'yearlyTiyin';
    yield object.yearlyTiyin == null
        ? null
        : serializers.serialize(object.yearlyTiyin, specifiedType: const FullType.nullable(int));
    yield r'trialDays';
    yield serializers.serialize(object.trialDays, specifiedType: const FullType(BillingPlansResponseTrialDaysEnum));
    yield r'premiumFeatures';
    yield serializers.serialize(
      object.premiumFeatures,
      specifiedType: const FullType(BuiltList, [FullType(PremiumFeature)]),
    );
    yield r'premiumLimits';
    yield object.premiumLimits == null
        ? null
        : serializers.serialize(object.premiumLimits, specifiedType: const FullType.nullable(SubscriptionLimits));
    yield r'providers';
    yield serializers.serialize(
      object.providers,
      specifiedType: const FullType(BuiltList, [FullType(BillingPlansResponseProvidersEnum)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    BillingPlansResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required BillingPlansResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'enabled':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.enabled = valueDes;
          break;
        case r'monthlyTiyin':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.monthlyTiyin = valueDes;
          break;
        case r'yearlyTiyin':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.yearlyTiyin = valueDes;
          break;
        case r'trialDays':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BillingPlansResponseTrialDaysEnum),
          ) as BillingPlansResponseTrialDaysEnum;
          result.trialDays = valueDes;
          break;
        case r'premiumFeatures':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PremiumFeature)]),
          ) as BuiltList<PremiumFeature>;
          result.premiumFeatures.replace(valueDes);
          break;
        case r'premiumLimits':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(SubscriptionLimits),
          ) as SubscriptionLimits?;
          if (valueDes == null) continue;
          result.premiumLimits.replace(valueDes);
          break;
        case r'providers':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(BillingPlansResponseProvidersEnum)]),
          ) as BuiltList<BillingPlansResponseProvidersEnum>;
          result.providers.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  BillingPlansResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = BillingPlansResponseBuilder();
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

class BillingPlansResponseTrialDaysEnum extends EnumClass {
  @BuiltValueEnumConst(wireNumber: 7)
  static const BillingPlansResponseTrialDaysEnum number7 = _$billingPlansResponseTrialDaysEnum_number7;
  @BuiltValueEnumConst(wireNumber: 11184809, fallback: true)
  static const BillingPlansResponseTrialDaysEnum unknownDefaultOpenApi =
      _$billingPlansResponseTrialDaysEnum_unknownDefaultOpenApi;

  static Serializer<BillingPlansResponseTrialDaysEnum> get serializer => _$billingPlansResponseTrialDaysEnumSerializer;

  const BillingPlansResponseTrialDaysEnum._(String name) : super(name);

  static BuiltSet<BillingPlansResponseTrialDaysEnum> get values => _$billingPlansResponseTrialDaysEnumValues;
  static BillingPlansResponseTrialDaysEnum valueOf(String name) => _$billingPlansResponseTrialDaysEnumValueOf(name);
}

class BillingPlansResponseProvidersEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'click')
  static const BillingPlansResponseProvidersEnum click = _$billingPlansResponseProvidersEnum_click;
  @BuiltValueEnumConst(wireName: r'payme')
  static const BillingPlansResponseProvidersEnum payme = _$billingPlansResponseProvidersEnum_payme;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const BillingPlansResponseProvidersEnum unknownDefaultOpenApi =
      _$billingPlansResponseProvidersEnum_unknownDefaultOpenApi;

  static Serializer<BillingPlansResponseProvidersEnum> get serializer => _$billingPlansResponseProvidersEnumSerializer;

  const BillingPlansResponseProvidersEnum._(String name) : super(name);

  static BuiltSet<BillingPlansResponseProvidersEnum> get values => _$billingPlansResponseProvidersEnumValues;
  static BillingPlansResponseProvidersEnum valueOf(String name) => _$billingPlansResponseProvidersEnumValueOf(name);
}
