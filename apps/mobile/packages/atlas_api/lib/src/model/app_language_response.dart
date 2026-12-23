//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/language.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_language_response.g.dart';

/// AppLanguageResponse
///
/// Properties:
/// * [country]
/// * [language]
@BuiltValue()
abstract class AppLanguageResponse implements Built<AppLanguageResponse, AppLanguageResponseBuilder> {
  @BuiltValueField(wireName: r'country')
  String? get country;

  @BuiltValueField(wireName: r'language')
  Language? get language;
  // enum languageEnum {  uz,  en,  ru,  };

  AppLanguageResponse._();

  factory AppLanguageResponse([void updates(AppLanguageResponseBuilder b)]) = _$AppLanguageResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppLanguageResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppLanguageResponse> get serializer => _$AppLanguageResponseSerializer();
}

class _$AppLanguageResponseSerializer implements PrimitiveSerializer<AppLanguageResponse> {
  @override
  final Iterable<Type> types = const [AppLanguageResponse, _$AppLanguageResponse];

  @override
  final String wireName = r'AppLanguageResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppLanguageResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'country';
    yield object.country == null
        ? null
        : serializers.serialize(object.country, specifiedType: const FullType.nullable(String));
    yield r'language';
    yield object.language == null
        ? null
        : serializers.serialize(object.language, specifiedType: const FullType.nullable(Language));
  }

  @override
  Object serialize(
    Serializers serializers,
    AppLanguageResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppLanguageResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'country':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.country = valueDes;
          break;
        case r'language':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(Language)) as Language?;
          if (valueDes == null) continue;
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
  AppLanguageResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppLanguageResponseBuilder();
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
