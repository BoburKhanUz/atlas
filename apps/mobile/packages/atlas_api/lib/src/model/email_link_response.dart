//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'email_link_response.g.dart';

/// EmailLinkResponse
///
/// Properties:
/// * [email] - The address now linked to the account and confirmed, as the server stores it (trimmed, lower case).
@BuiltValue()
abstract class EmailLinkResponse implements Built<EmailLinkResponse, EmailLinkResponseBuilder> {
  /// The address now linked to the account and confirmed, as the server stores it (trimmed, lower case).
  @BuiltValueField(wireName: r'email')
  String get email;

  EmailLinkResponse._();

  factory EmailLinkResponse([void updates(EmailLinkResponseBuilder b)]) = _$EmailLinkResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(EmailLinkResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<EmailLinkResponse> get serializer => _$EmailLinkResponseSerializer();
}

class _$EmailLinkResponseSerializer implements PrimitiveSerializer<EmailLinkResponse> {
  @override
  final Iterable<Type> types = const [EmailLinkResponse, _$EmailLinkResponse];

  @override
  final String wireName = r'EmailLinkResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    EmailLinkResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(object.email, specifiedType: const FullType(String));
  }

  @override
  Object serialize(Serializers serializers, EmailLinkResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required EmailLinkResponseBuilder result,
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
  EmailLinkResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = EmailLinkResponseBuilder();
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
