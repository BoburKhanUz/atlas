//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_version_response.g.dart';

/// AppVersionResponse
///
/// Properties:
/// * [minimumVersion]
@BuiltValue()
abstract class AppVersionResponse implements Built<AppVersionResponse, AppVersionResponseBuilder> {
  @BuiltValueField(wireName: r'minimumVersion')
  String? get minimumVersion;

  AppVersionResponse._();

  factory AppVersionResponse([void updates(AppVersionResponseBuilder b)]) = _$AppVersionResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppVersionResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppVersionResponse> get serializer => _$AppVersionResponseSerializer();
}

class _$AppVersionResponseSerializer implements PrimitiveSerializer<AppVersionResponse> {
  @override
  final Iterable<Type> types = const [AppVersionResponse, _$AppVersionResponse];

  @override
  final String wireName = r'AppVersionResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppVersionResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'minimumVersion';
    yield object.minimumVersion == null
        ? null
        : serializers.serialize(object.minimumVersion, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    AppVersionResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppVersionResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'minimumVersion':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.minimumVersion = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppVersionResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppVersionResponseBuilder();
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
