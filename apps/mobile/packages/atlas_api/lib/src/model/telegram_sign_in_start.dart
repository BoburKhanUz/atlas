//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_sign_in_start.g.dart';

/// A sign-in attempt through the Telegram bot. The app keeps in its secure storage until the attempt ends: attemptId and secret; the step the sign-in is at (the bot's code, or the SMS proof); its deadline (expiresInSeconds from this answer; after TELEGRAM_PROOF_REQUIRED a new one, ten minutes from that answer); and, once POST /api/v1/auth/telegram/sms-code answered, the number it sent to and when a code can be asked for again.
///
/// Properties:
/// * [attemptId] - Names the attempt; it is also in the link.
/// * [secret] - Proves that the code is typed in the app that began the attempt. Never in a link, a log or an error report.
/// * [url] - https://t.me/<bot>?start=<attemptId>: open it in Telegram.
/// * [expiresInSeconds] - How long the bot's code can be typed at the latest; a code itself lasts five minutes.
@BuiltValue()
abstract class TelegramSignInStart implements Built<TelegramSignInStart, TelegramSignInStartBuilder> {
  /// Names the attempt; it is also in the link.
  @BuiltValueField(wireName: r'attemptId')
  String get attemptId;

  /// Proves that the code is typed in the app that began the attempt. Never in a link, a log or an error report.
  @BuiltValueField(wireName: r'secret')
  String get secret;

  /// https://t.me/<bot>?start=<attemptId>: open it in Telegram.
  @BuiltValueField(wireName: r'url')
  String get url;

  /// How long the bot's code can be typed at the latest; a code itself lasts five minutes.
  @BuiltValueField(wireName: r'expiresInSeconds')
  int get expiresInSeconds;

  TelegramSignInStart._();

  factory TelegramSignInStart([void updates(TelegramSignInStartBuilder b)]) = _$TelegramSignInStart;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramSignInStartBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramSignInStart> get serializer => _$TelegramSignInStartSerializer();
}

class _$TelegramSignInStartSerializer implements PrimitiveSerializer<TelegramSignInStart> {
  @override
  final Iterable<Type> types = const [TelegramSignInStart, _$TelegramSignInStart];

  @override
  final String wireName = r'TelegramSignInStart';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramSignInStart object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'attemptId';
    yield serializers.serialize(object.attemptId, specifiedType: const FullType(String));
    yield r'secret';
    yield serializers.serialize(object.secret, specifiedType: const FullType(String));
    yield r'url';
    yield serializers.serialize(object.url, specifiedType: const FullType(String));
    yield r'expiresInSeconds';
    yield serializers.serialize(object.expiresInSeconds, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    TelegramSignInStart object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramSignInStartBuilder result,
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
        case r'url':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.url = valueDes;
          break;
        case r'expiresInSeconds':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.expiresInSeconds = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  TelegramSignInStart deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramSignInStartBuilder();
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
