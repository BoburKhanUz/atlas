//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_attempt_request.g.dart';

/// TelegramAttemptRequest
///
/// Properties:
/// * [attemptId] - The attemptId of the start answer.
/// * [secret] - The secret of the start answer.
@BuiltValue()
abstract class TelegramAttemptRequest implements Built<TelegramAttemptRequest, TelegramAttemptRequestBuilder> {
  /// The attemptId of the start answer.
  @BuiltValueField(wireName: r'attemptId')
  String get attemptId;

  /// The secret of the start answer.
  @BuiltValueField(wireName: r'secret')
  String get secret;

  TelegramAttemptRequest._();

  factory TelegramAttemptRequest([void updates(TelegramAttemptRequestBuilder b)]) = _$TelegramAttemptRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramAttemptRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramAttemptRequest> get serializer => _$TelegramAttemptRequestSerializer();
}

class _$TelegramAttemptRequestSerializer implements PrimitiveSerializer<TelegramAttemptRequest> {
  @override
  final Iterable<Type> types = const [TelegramAttemptRequest, _$TelegramAttemptRequest];

  @override
  final String wireName = r'TelegramAttemptRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramAttemptRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'attemptId';
    yield serializers.serialize(object.attemptId, specifiedType: const FullType(String));
    yield r'secret';
    yield serializers.serialize(object.secret, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    TelegramAttemptRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramAttemptRequestBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  TelegramAttemptRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramAttemptRequestBuilder();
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
