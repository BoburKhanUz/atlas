//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'register_code_request.g.dart';

/// RegisterCodeRequest
///
/// Properties:
/// * [email]
@BuiltValue()
abstract class RegisterCodeRequest implements Built<RegisterCodeRequest, RegisterCodeRequestBuilder> {
  @BuiltValueField(wireName: r'email')
  String get email;

  RegisterCodeRequest._();

  factory RegisterCodeRequest([void updates(RegisterCodeRequestBuilder b)]) = _$RegisterCodeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RegisterCodeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RegisterCodeRequest> get serializer => _$RegisterCodeRequestSerializer();
}

class _$RegisterCodeRequestSerializer implements PrimitiveSerializer<RegisterCodeRequest> {
  @override
  final Iterable<Type> types = const [RegisterCodeRequest, _$RegisterCodeRequest];

  @override
  final String wireName = r'RegisterCodeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RegisterCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    RegisterCodeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RegisterCodeRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'email':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.email = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RegisterCodeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RegisterCodeRequestBuilder();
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
