//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'store_plan_ids.g.dart';

/// A store's id for each plan: Google Play's base plan ids of the subscription, or the App Store's product ids.
///
/// Properties:
/// * [monthly]
/// * [yearly]
@BuiltValue()
abstract class StorePlanIds implements Built<StorePlanIds, StorePlanIdsBuilder> {
  @BuiltValueField(wireName: r'monthly')
  String get monthly;

  @BuiltValueField(wireName: r'yearly')
  String get yearly;

  StorePlanIds._();

  factory StorePlanIds([void updates(StorePlanIdsBuilder b)]) = _$StorePlanIds;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StorePlanIdsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StorePlanIds> get serializer => _$StorePlanIdsSerializer();
}

class _$StorePlanIdsSerializer implements PrimitiveSerializer<StorePlanIds> {
  @override
  final Iterable<Type> types = const [StorePlanIds, _$StorePlanIds];

  @override
  final String wireName = r'StorePlanIds';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StorePlanIds object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'monthly';
    yield serializers.serialize(object.monthly, specifiedType: const FullType(String));
    yield r'yearly';
    yield serializers.serialize(object.yearly, specifiedType: const FullType(String));
  }

  @override
  Object serialize(Serializers serializers, StorePlanIds object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StorePlanIdsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'monthly':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.monthly = valueDes;
          break;
        case r'yearly':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.yearly = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StorePlanIds deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StorePlanIdsBuilder();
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
