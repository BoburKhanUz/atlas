//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_link_start.g.dart';

/// A link that opens the bot to link a Telegram account. Never in a log or an error report.
///
/// Properties:
/// * [url] - https://t.me/<bot>?start=ln_…: open it in Telegram.
/// * [expiresInSeconds] - How long the bot's code can be typed at the latest: ten minutes to open the link and five for the code.
@BuiltValue()
abstract class TelegramLinkStart implements Built<TelegramLinkStart, TelegramLinkStartBuilder> {
  /// https://t.me/<bot>?start=ln_…: open it in Telegram.
  @BuiltValueField(wireName: r'url')
  String get url;

  /// How long the bot's code can be typed at the latest: ten minutes to open the link and five for the code.
  @BuiltValueField(wireName: r'expiresInSeconds')
  int get expiresInSeconds;

  TelegramLinkStart._();

  factory TelegramLinkStart([void updates(TelegramLinkStartBuilder b)]) = _$TelegramLinkStart;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramLinkStartBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramLinkStart> get serializer => _$TelegramLinkStartSerializer();
}

class _$TelegramLinkStartSerializer implements PrimitiveSerializer<TelegramLinkStart> {
  @override
  final Iterable<Type> types = const [TelegramLinkStart, _$TelegramLinkStart];

  @override
  final String wireName = r'TelegramLinkStart';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramLinkStart object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'url';
    yield serializers.serialize(object.url, specifiedType: const FullType(String));
    yield r'expiresInSeconds';
    yield serializers.serialize(object.expiresInSeconds, specifiedType: const FullType(int));
  }

  @override
  Object serialize(Serializers serializers, TelegramLinkStart object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramLinkStartBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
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
  TelegramLinkStart deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramLinkStartBuilder();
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
