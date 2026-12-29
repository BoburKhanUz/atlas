//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'profile_telegram_link_verify_request.g.dart';

/// ProfileTelegramLinkVerifyRequest
///
/// Properties:
/// * [code] - The six digits the bot sent. Anything else is refused on field `code`.
@BuiltValue()
abstract class ProfileTelegramLinkVerifyRequest
    implements Built<ProfileTelegramLinkVerifyRequest, ProfileTelegramLinkVerifyRequestBuilder> {
  /// The six digits the bot sent. Anything else is refused on field `code`.
  @BuiltValueField(wireName: r'code')
  String get code;

  ProfileTelegramLinkVerifyRequest._();

  factory ProfileTelegramLinkVerifyRequest([void updates(ProfileTelegramLinkVerifyRequestBuilder b)]) =
      _$ProfileTelegramLinkVerifyRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ProfileTelegramLinkVerifyRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ProfileTelegramLinkVerifyRequest> get serializer => _$ProfileTelegramLinkVerifyRequestSerializer();
}

class _$ProfileTelegramLinkVerifyRequestSerializer implements PrimitiveSerializer<ProfileTelegramLinkVerifyRequest> {
  @override
  final Iterable<Type> types = const [ProfileTelegramLinkVerifyRequest, _$ProfileTelegramLinkVerifyRequest];

  @override
  final String wireName = r'ProfileTelegramLinkVerifyRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ProfileTelegramLinkVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    ProfileTelegramLinkVerifyRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ProfileTelegramLinkVerifyRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'code':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.code = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ProfileTelegramLinkVerifyRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ProfileTelegramLinkVerifyRequestBuilder();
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
