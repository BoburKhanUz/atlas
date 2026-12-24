//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'subscription_limits.g.dart';

/// Daily AI limits per kind (calls a Tashkent day) and how many wardrobe items can be added.
///
/// Properties:
/// * [stylistChat]
/// * [outfitExplanation]
/// * [clothingAnalysis]
/// * [colorAnalysis]
/// * [purchaseCheck] - Purchase checks (Xarid maslahati) a Tashkent day.
/// * [wardrobeItems]
@BuiltValue()
abstract class SubscriptionLimits implements Built<SubscriptionLimits, SubscriptionLimitsBuilder> {
  @BuiltValueField(wireName: r'stylistChat')
  int get stylistChat;

  @BuiltValueField(wireName: r'outfitExplanation')
  int get outfitExplanation;

  @BuiltValueField(wireName: r'clothingAnalysis')
  int get clothingAnalysis;

  @BuiltValueField(wireName: r'colorAnalysis')
  int get colorAnalysis;

  /// Purchase checks (Xarid maslahati) a Tashkent day.
  @BuiltValueField(wireName: r'purchaseCheck')
  int get purchaseCheck;

  @BuiltValueField(wireName: r'wardrobeItems')
  int? get wardrobeItems;

  SubscriptionLimits._();

  factory SubscriptionLimits([void updates(SubscriptionLimitsBuilder b)]) = _$SubscriptionLimits;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SubscriptionLimitsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SubscriptionLimits> get serializer => _$SubscriptionLimitsSerializer();
}

class _$SubscriptionLimitsSerializer implements PrimitiveSerializer<SubscriptionLimits> {
  @override
  final Iterable<Type> types = const [SubscriptionLimits, _$SubscriptionLimits];

  @override
  final String wireName = r'SubscriptionLimits';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SubscriptionLimits object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'stylistChat';
    yield serializers.serialize(object.stylistChat, specifiedType: const FullType(int));
    yield r'outfitExplanation';
    yield serializers.serialize(object.outfitExplanation, specifiedType: const FullType(int));
    yield r'clothingAnalysis';
    yield serializers.serialize(object.clothingAnalysis, specifiedType: const FullType(int));
    yield r'colorAnalysis';
    yield serializers.serialize(object.colorAnalysis, specifiedType: const FullType(int));
    yield r'purchaseCheck';
    yield serializers.serialize(object.purchaseCheck, specifiedType: const FullType(int));
    yield r'wardrobeItems';
    yield object.wardrobeItems == null
        ? null
        : serializers.serialize(object.wardrobeItems, specifiedType: const FullType.nullable(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    SubscriptionLimits object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SubscriptionLimitsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'stylistChat':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.stylistChat = valueDes;
          break;
        case r'outfitExplanation':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.outfitExplanation = valueDes;
          break;
        case r'clothingAnalysis':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.clothingAnalysis = valueDes;
          break;
        case r'colorAnalysis':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.colorAnalysis = valueDes;
          break;
        case r'purchaseCheck':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.purchaseCheck = valueDes;
          break;
        case r'wardrobeItems':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.wardrobeItems = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SubscriptionLimits deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SubscriptionLimitsBuilder();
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
