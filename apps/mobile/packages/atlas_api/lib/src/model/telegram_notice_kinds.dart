//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_notice_kinds.g.dart';

/// Which kinds of message the bot sends now (the owner's switches). The app shows only these; the user's own choice is in notifications.
///
/// Properties:
/// * [newSignIn] - A new sign-in to the account.
/// * [premium] - A payment for Premium received, and Premium that ends within three days and does not renew itself.
/// * [morningOutfit] - The morning outfit with today's weather.
/// * [garmentAnalysis] - The photos sent to the wardrobe are analysed.
@BuiltValue()
abstract class TelegramNoticeKinds implements Built<TelegramNoticeKinds, TelegramNoticeKindsBuilder> {
  /// A new sign-in to the account.
  @BuiltValueField(wireName: r'newSignIn')
  bool get newSignIn;

  /// A payment for Premium received, and Premium that ends within three days and does not renew itself.
  @BuiltValueField(wireName: r'premium')
  bool get premium;

  /// The morning outfit with today's weather.
  @BuiltValueField(wireName: r'morningOutfit')
  bool get morningOutfit;

  /// The photos sent to the wardrobe are analysed.
  @BuiltValueField(wireName: r'garmentAnalysis')
  bool get garmentAnalysis;

  TelegramNoticeKinds._();

  factory TelegramNoticeKinds([void updates(TelegramNoticeKindsBuilder b)]) = _$TelegramNoticeKinds;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramNoticeKindsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramNoticeKinds> get serializer => _$TelegramNoticeKindsSerializer();
}

class _$TelegramNoticeKindsSerializer implements PrimitiveSerializer<TelegramNoticeKinds> {
  @override
  final Iterable<Type> types = const [TelegramNoticeKinds, _$TelegramNoticeKinds];

  @override
  final String wireName = r'TelegramNoticeKinds';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramNoticeKinds object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'newSignIn';
    yield serializers.serialize(object.newSignIn, specifiedType: const FullType(bool));
    yield r'premium';
    yield serializers.serialize(object.premium, specifiedType: const FullType(bool));
    yield r'morningOutfit';
    yield serializers.serialize(object.morningOutfit, specifiedType: const FullType(bool));
    yield r'garmentAnalysis';
    yield serializers.serialize(object.garmentAnalysis, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(
    Serializers serializers,
    TelegramNoticeKinds object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramNoticeKindsBuilder result,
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
        case r'morningOutfit':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.morningOutfit = valueDes;
          break;
        case r'garmentAnalysis':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.garmentAnalysis = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  TelegramNoticeKinds deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramNoticeKindsBuilder();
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
