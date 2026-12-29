//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/telegram_notice_kinds.dart';
import 'package:atlas_api/src/model/telegram_notifications.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'profile_telegram.g.dart';

/// The Telegram account linked to the user's account (docs/plan/TG-telegram-bot.md, TG3 design).
///
/// Properties:
/// * [linked] - A Telegram account is linked.
/// * [linkedAt] - Since when; null while none is linked.
/// * [blocked] - The user blocked the bot in Telegram, so nothing is sent. Opening botUrl and pressing Start (or unblocking the bot) ends it.
/// * [botUrl] - https://t.me/<bot>; null while no bot is connected.
/// * [canUnlink] - Unlinking would leave another way in. False while none is linked.
/// * [offered]
/// * [notifications]
@BuiltValue()
abstract class ProfileTelegram implements Built<ProfileTelegram, ProfileTelegramBuilder> {
  /// A Telegram account is linked.
  @BuiltValueField(wireName: r'linked')
  bool get linked;

  /// Since when; null while none is linked.
  @BuiltValueField(wireName: r'linkedAt')
  DateTime? get linkedAt;

  /// The user blocked the bot in Telegram, so nothing is sent. Opening botUrl and pressing Start (or unblocking the bot) ends it.
  @BuiltValueField(wireName: r'blocked')
  bool get blocked;

  /// https://t.me/<bot>; null while no bot is connected.
  @BuiltValueField(wireName: r'botUrl')
  String? get botUrl;

  /// Unlinking would leave another way in. False while none is linked.
  @BuiltValueField(wireName: r'canUnlink')
  bool get canUnlink;

  @BuiltValueField(wireName: r'offered')
  TelegramNoticeKinds get offered;

  @BuiltValueField(wireName: r'notifications')
  TelegramNotifications? get notifications;

  ProfileTelegram._();

  factory ProfileTelegram([void updates(ProfileTelegramBuilder b)]) = _$ProfileTelegram;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ProfileTelegramBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ProfileTelegram> get serializer => _$ProfileTelegramSerializer();
}

class _$ProfileTelegramSerializer implements PrimitiveSerializer<ProfileTelegram> {
  @override
  final Iterable<Type> types = const [ProfileTelegram, _$ProfileTelegram];

  @override
  final String wireName = r'ProfileTelegram';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ProfileTelegram object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'linked';
    yield serializers.serialize(object.linked, specifiedType: const FullType(bool));
    yield r'linkedAt';
    yield object.linkedAt == null
        ? null
        : serializers.serialize(object.linkedAt, specifiedType: const FullType.nullable(DateTime));
    yield r'blocked';
    yield serializers.serialize(object.blocked, specifiedType: const FullType(bool));
    yield r'botUrl';
    yield object.botUrl == null
        ? null
        : serializers.serialize(object.botUrl, specifiedType: const FullType.nullable(String));
    yield r'canUnlink';
    yield serializers.serialize(object.canUnlink, specifiedType: const FullType(bool));
    yield r'offered';
    yield serializers.serialize(object.offered, specifiedType: const FullType(TelegramNoticeKinds));
    yield r'notifications';
    yield object.notifications == null
        ? null
        : serializers.serialize(object.notifications, specifiedType: const FullType.nullable(TelegramNotifications));
  }

  @override
  Object serialize(Serializers serializers, ProfileTelegram object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ProfileTelegramBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'linked':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.linked = valueDes;
          break;
        case r'linkedAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.linkedAt = valueDes;
          break;
        case r'blocked':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.blocked = valueDes;
          break;
        case r'botUrl':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.botUrl = valueDes;
          break;
        case r'canUnlink':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.canUnlink = valueDes;
          break;
        case r'offered':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(TelegramNoticeKinds)) as TelegramNoticeKinds;
          result.offered.replace(valueDes);
          break;
        case r'notifications':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(TelegramNotifications),
          ) as TelegramNotifications?;
          if (valueDes == null) continue;
          result.notifications.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ProfileTelegram deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ProfileTelegramBuilder();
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
