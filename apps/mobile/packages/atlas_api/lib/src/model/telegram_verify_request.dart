//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_verify_request.g.dart';

/// TelegramVerifyRequest
///
/// Properties:
/// * [attemptId] - The attemptId of the start answer.
/// * [secret] - The secret of the start answer.
/// * [code] - The six digits: from the bot (verify) or the SMS (sms-verify). Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
/// * [deviceName] - Mobile only: a label for the device in the session list (ignored for web).
@BuiltValue()
abstract class TelegramVerifyRequest implements Built<TelegramVerifyRequest, TelegramVerifyRequestBuilder> {
  /// The attemptId of the start answer.
  @BuiltValueField(wireName: r'attemptId')
  String get attemptId;

  /// The secret of the start answer.
  @BuiltValueField(wireName: r'secret')
  String get secret;

  /// The six digits: from the bot (verify) or the SMS (sms-verify). Anything else is refused on field `code`: \"Kod 6 ta raqamdan iborat bo‘lishi kerak.\"
  @BuiltValueField(wireName: r'code')
  String get code;

  /// Mobile only: a label for the device in the session list (ignored for web).
  @BuiltValueField(wireName: r'deviceName')
  String? get deviceName;

  TelegramVerifyRequest._();

  factory TelegramVerifyRequest([void updates(TelegramVerifyRequestBuilder b)]) = _$TelegramVerifyRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramVerifyRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramVerifyRequest> get serializer => _$TelegramVerifyRequestSerializer();
}

class _$TelegramVerifyRequestSerializer implements PrimitiveSerializer<TelegramVerifyRequest> {
  @override
  final Iterable<Type> types = const [TelegramVerifyRequest, _$TelegramVerifyRequest];

  @override
  final String wireName = r'TelegramVerifyRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'attemptId';
    yield serializers.serialize(object.attemptId, specifiedType: const FullType(String));
    yield r'secret';
    yield serializers.serialize(object.secret, specifiedType: const FullType(String));
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
    if (object.deviceName != null) {
      yield r'deviceName';
      yield serializers.serialize(object.deviceName, specifiedType: const FullType(String));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    TelegramVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramVerifyRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'attemptId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.attemptId = valueDes;
          break;
        case r'secret':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.secret = valueDes;
          break;
        case r'code':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.code = valueDes;
          break;
        case r'deviceName':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.deviceName = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  TelegramVerifyRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramVerifyRequestBuilder();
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
