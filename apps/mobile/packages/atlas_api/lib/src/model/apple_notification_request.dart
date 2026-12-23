//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'apple_notification_request.g.dart';

/// An App Store Server Notification V2: the notification as a JWS signed by Apple (x5c chain to Apple Root CA - G3).
///
/// Properties:
/// * [signedPayload]
@BuiltValue()
abstract class AppleNotificationRequest implements Built<AppleNotificationRequest, AppleNotificationRequestBuilder> {
  @BuiltValueField(wireName: r'signedPayload')
  String get signedPayload;

  AppleNotificationRequest._();

  factory AppleNotificationRequest([void updates(AppleNotificationRequestBuilder b)]) = _$AppleNotificationRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppleNotificationRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppleNotificationRequest> get serializer => _$AppleNotificationRequestSerializer();
}

class _$AppleNotificationRequestSerializer implements PrimitiveSerializer<AppleNotificationRequest> {
  @override
  final Iterable<Type> types = const [AppleNotificationRequest, _$AppleNotificationRequest];

  @override
  final String wireName = r'AppleNotificationRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppleNotificationRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'signedPayload';
    yield serializers.serialize(object.signedPayload, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    AppleNotificationRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppleNotificationRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'signedPayload':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.signedPayload = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppleNotificationRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppleNotificationRequestBuilder();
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
