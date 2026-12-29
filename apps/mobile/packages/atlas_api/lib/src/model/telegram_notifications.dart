//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/telegram_city.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_notifications.g.dart';

/// What the bot sends to the user. A new link has newSignIn and premium on, the others off, and morningTime 08:00.
///
/// Properties:
/// * [newSignIn] - A new sign-in to the account.
/// * [premium] - A payment for Premium received, and Premium that ends within three days and does not renew itself.
/// * [garmentAnalysis] - The photos sent to the wardrobe are analysed.
/// * [morningOutfit] - The morning outfit with today's weather. On, morningCity is needed. A morning on which no outfit can be made (the wardrobe has no top with a bottom, or no dress, or no shoes) brings no message.
/// * [morningTime] - When, by Tashkent time: from 05:00 to 12:00 in half hours.
/// * [morningCity]
@BuiltValue()
abstract class TelegramNotifications implements Built<TelegramNotifications, TelegramNotificationsBuilder> {
  /// A new sign-in to the account.
  @BuiltValueField(wireName: r'newSignIn')
  bool get newSignIn;

  /// A payment for Premium received, and Premium that ends within three days and does not renew itself.
  @BuiltValueField(wireName: r'premium')
  bool get premium;

  /// The photos sent to the wardrobe are analysed.
  @BuiltValueField(wireName: r'garmentAnalysis')
  bool get garmentAnalysis;

  /// The morning outfit with today's weather. On, morningCity is needed. A morning on which no outfit can be made (the wardrobe has no top with a bottom, or no dress, or no shoes) brings no message.
  @BuiltValueField(wireName: r'morningOutfit')
  bool get morningOutfit;

  /// When, by Tashkent time: from 05:00 to 12:00 in half hours.
  @BuiltValueField(wireName: r'morningTime')
  String get morningTime;

  @BuiltValueField(wireName: r'morningCity')
  TelegramCity? get morningCity;
  // enum morningCityEnum {  tashkent,  samarkand,  bukhara,  andijan,  namangan,  fergana,  nukus,  karshi,  termez,  jizzakh,  gulistan,  navoi,  urgench,  };

  TelegramNotifications._();

  factory TelegramNotifications([void updates(TelegramNotificationsBuilder b)]) = _$TelegramNotifications;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramNotificationsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramNotifications> get serializer => _$TelegramNotificationsSerializer();
}

class _$TelegramNotificationsSerializer implements PrimitiveSerializer<TelegramNotifications> {
  @override
  final Iterable<Type> types = const [TelegramNotifications, _$TelegramNotifications];

  @override
  final String wireName = r'TelegramNotifications';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramNotifications object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'newSignIn';
    yield serializers.serialize(object.newSignIn, specifiedType: const FullType(bool));
    yield r'premium';
    yield serializers.serialize(object.premium, specifiedType: const FullType(bool));
    yield r'garmentAnalysis';
    yield serializers.serialize(object.garmentAnalysis, specifiedType: const FullType(bool));
    yield r'morningOutfit';
    yield serializers.serialize(object.morningOutfit, specifiedType: const FullType(bool));
    yield r'morningTime';
    yield serializers.serialize(object.morningTime, specifiedType: const FullType(String));
    yield r'morningCity';
    yield object.morningCity == null
        ? null
        : serializers.serialize(object.morningCity, specifiedType: const FullType.nullable(TelegramCity));
  }

  @override
  Object serialize(
    Serializers serializers,
    TelegramNotifications object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramNotificationsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'newSignIn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.newSignIn = valueDes;
          break;
        case r'premium':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.premium = valueDes;
          break;
        case r'garmentAnalysis':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.garmentAnalysis = valueDes;
          break;
        case r'morningOutfit':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.morningOutfit = valueDes;
          break;
        case r'morningTime':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.morningTime = valueDes;
          break;
        case r'morningCity':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(TelegramCity)) as TelegramCity?;
          if (valueDes == null) continue;
          result.morningCity = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  TelegramNotifications deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramNotificationsBuilder();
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
