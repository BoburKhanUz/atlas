//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_support_response.g.dart';

/// AppSupportResponse
///
/// Properties:
/// * [email]
/// * [faqUrl]
/// * [telegram]
@BuiltValue()
abstract class AppSupportResponse implements Built<AppSupportResponse, AppSupportResponseBuilder> {
  @BuiltValueField(wireName: r'email')
  String? get email;

  @BuiltValueField(wireName: r'faqUrl')
  String? get faqUrl;

  @BuiltValueField(wireName: r'telegram')
  String? get telegram;

  AppSupportResponse._();

  factory AppSupportResponse([void updates(AppSupportResponseBuilder b)]) = _$AppSupportResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppSupportResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppSupportResponse> get serializer => _$AppSupportResponseSerializer();
}

class _$AppSupportResponseSerializer implements PrimitiveSerializer<AppSupportResponse> {
  @override
  final Iterable<Type> types = const [AppSupportResponse, _$AppSupportResponse];

  @override
  final String wireName = r'AppSupportResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppSupportResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield object.email == null
        ? null
        : serializers.serialize(object.email, specifiedType: const FullType.nullable(String));
    yield r'faqUrl';
    yield object.faqUrl == null
        ? null
        : serializers.serialize(object.faqUrl, specifiedType: const FullType.nullable(String));
    yield r'telegram';
    yield object.telegram == null
        ? null
        : serializers.serialize(object.telegram, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    AppSupportResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppSupportResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'email':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.email = valueDes;
          break;
        case r'faqUrl':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.faqUrl = valueDes;
          break;
        case r'telegram':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.telegram = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppSupportResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppSupportResponseBuilder();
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
