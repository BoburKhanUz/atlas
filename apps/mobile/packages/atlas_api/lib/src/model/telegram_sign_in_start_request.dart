//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/language.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_sign_in_start_request.g.dart';

/// TelegramSignInStartRequest
///
/// Properties:
/// * [language] - The language the user chose in the app: the bot writes in it, and an account this sign-in creates gets it. uz when absent. Another value is refused with VALIDATION_ERROR on field `language`.
@BuiltValue()
abstract class TelegramSignInStartRequest
    implements Built<TelegramSignInStartRequest, TelegramSignInStartRequestBuilder> {
  /// The language the user chose in the app: the bot writes in it, and an account this sign-in creates gets it. uz when absent. Another value is refused with VALIDATION_ERROR on field `language`.
  @BuiltValueField(wireName: r'language')
  Language? get language;
  // enum languageEnum {  uz,  en,  ru,  };

  TelegramSignInStartRequest._();

  factory TelegramSignInStartRequest([void updates(TelegramSignInStartRequestBuilder b)]) =
      _$TelegramSignInStartRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(TelegramSignInStartRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<TelegramSignInStartRequest> get serializer => _$TelegramSignInStartRequestSerializer();
}

class _$TelegramSignInStartRequestSerializer implements PrimitiveSerializer<TelegramSignInStartRequest> {
  @override
  final Iterable<Type> types = const [TelegramSignInStartRequest, _$TelegramSignInStartRequest];

  @override
  final String wireName = r'TelegramSignInStartRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    TelegramSignInStartRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.language != null) {
      yield r'language';
      yield serializers.serialize(object.language, specifiedType: const FullType(Language));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    TelegramSignInStartRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required TelegramSignInStartRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'language':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(Language)) as Language;
          result.language = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  TelegramSignInStartRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = TelegramSignInStartRequestBuilder();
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
