//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_landing_response.g.dart';

/// AppLandingResponse
///
/// Properties:
/// * [appStore]
/// * [googlePlay]
@BuiltValue()
abstract class AppLandingResponse implements Built<AppLandingResponse, AppLandingResponseBuilder> {
  @BuiltValueField(wireName: r'appStore')
  String? get appStore;

  @BuiltValueField(wireName: r'googlePlay')
  String? get googlePlay;

  AppLandingResponse._();

  factory AppLandingResponse([void updates(AppLandingResponseBuilder b)]) = _$AppLandingResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppLandingResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppLandingResponse> get serializer => _$AppLandingResponseSerializer();
}

class _$AppLandingResponseSerializer implements PrimitiveSerializer<AppLandingResponse> {
  @override
  final Iterable<Type> types = const [AppLandingResponse, _$AppLandingResponse];

  @override
  final String wireName = r'AppLandingResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppLandingResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'appStore';
    yield object.appStore == null
        ? null
        : serializers.serialize(object.appStore, specifiedType: const FullType.nullable(String));
    yield r'googlePlay';
    yield object.googlePlay == null
        ? null
        : serializers.serialize(object.googlePlay, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    AppLandingResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppLandingResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'appStore':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.appStore = valueDes;
          break;
        case r'googlePlay':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.googlePlay = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppLandingResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppLandingResponseBuilder();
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
