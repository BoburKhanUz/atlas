//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/pub_sub_push_request_message.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'pub_sub_push_request.g.dart';

/// A Pub/Sub push of a Google Play real-time developer notification; message.data is the notification's JSON, base64.
///
/// Properties:
/// * [message]
/// * [subscription]
@BuiltValue()
abstract class PubSubPushRequest implements Built<PubSubPushRequest, PubSubPushRequestBuilder> {
  @BuiltValueField(wireName: r'message')
  PubSubPushRequestMessage get message;

  @BuiltValueField(wireName: r'subscription')
  String? get subscription;

  PubSubPushRequest._();

  factory PubSubPushRequest([void updates(PubSubPushRequestBuilder b)]) = _$PubSubPushRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PubSubPushRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PubSubPushRequest> get serializer => _$PubSubPushRequestSerializer();
}

class _$PubSubPushRequestSerializer implements PrimitiveSerializer<PubSubPushRequest> {
  @override
  final Iterable<Type> types = const [PubSubPushRequest, _$PubSubPushRequest];

  @override
  final String wireName = r'PubSubPushRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PubSubPushRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'message';
    yield serializers.serialize(object.message, specifiedType: const FullType(PubSubPushRequestMessage));
    if (object.subscription != null) {
      yield r'subscription';
      yield serializers.serialize(object.subscription, specifiedType: const FullType(String));
    }
  }

  @override
  Object serialize(Serializers serializers, PubSubPushRequest object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PubSubPushRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'message':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PubSubPushRequestMessage),
          ) as PubSubPushRequestMessage;
          result.message.replace(valueDes);
          break;
        case r'subscription':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.subscription = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PubSubPushRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PubSubPushRequestBuilder();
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
