//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/language.dart';
import 'package:atlas_api/src/model/date.dart';
import 'package:atlas_api/src/model/preferences_row.dart';
import 'package:atlas_api/src/model/profile_row.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'profile_patch_response_user.g.dart';

/// ProfilePatchResponseUser
///
/// Properties:
/// * [email]
/// * [emailVerified] - Whether the account's address is confirmed (AU): true once a code e-mailed to it was used to sign in, to link it or to register; false for an address never confirmed, which its owner can confirm with POST /api/v1/profile/email/code and /verify, and for an account without one. This server always sends it; an older server does not, so a client reads its absence as unknown.
/// * [id]
/// * [name]
/// * [preferences]
/// * [profile]
/// * [birthDate]
/// * [phone]
/// * [language] - The user's language (B10): the language of the e-mails the server sends them; the same value as preferences.language, uz for an account without preferences. This server always sends it; a server older than contract 0.3.0 does not, so a client reads its absence as unknown.
@BuiltValue()
abstract class ProfilePatchResponseUser implements Built<ProfilePatchResponseUser, ProfilePatchResponseUserBuilder> {
  @BuiltValueField(wireName: r'email')
  String? get email;

  /// Whether the account's address is confirmed (AU): true once a code e-mailed to it was used to sign in, to link it or to register; false for an address never confirmed, which its owner can confirm with POST /api/v1/profile/email/code and /verify, and for an account without one. This server always sends it; an older server does not, so a client reads its absence as unknown.
  @BuiltValueField(wireName: r'emailVerified')
  bool? get emailVerified;

  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'name')
  String? get name;

  @BuiltValueField(wireName: r'preferences')
  PreferencesRow? get preferences;

  @BuiltValueField(wireName: r'profile')
  ProfileRow? get profile;

  @BuiltValueField(wireName: r'birthDate')
  Date? get birthDate;

  @BuiltValueField(wireName: r'phone')
  String? get phone;

  /// The user's language (B10): the language of the e-mails the server sends them; the same value as preferences.language, uz for an account without preferences. This server always sends it; a server older than contract 0.3.0 does not, so a client reads its absence as unknown.
  @BuiltValueField(wireName: r'language')
  Language? get language;
  // enum languageEnum {  uz,  en,  ru,  };

  ProfilePatchResponseUser._();

  factory ProfilePatchResponseUser([void updates(ProfilePatchResponseUserBuilder b)]) = _$ProfilePatchResponseUser;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ProfilePatchResponseUserBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ProfilePatchResponseUser> get serializer => _$ProfilePatchResponseUserSerializer();
}

class _$ProfilePatchResponseUserSerializer implements PrimitiveSerializer<ProfilePatchResponseUser> {
  @override
  final Iterable<Type> types = const [ProfilePatchResponseUser, _$ProfilePatchResponseUser];

  @override
  final String wireName = r'ProfilePatchResponseUser';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ProfilePatchResponseUser object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield object.email == null
        ? null
        : serializers.serialize(object.email, specifiedType: const FullType.nullable(String));
    if (object.emailVerified != null) {
      yield r'emailVerified';
      yield serializers.serialize(object.emailVerified, specifiedType: const FullType(bool));
    }
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'name';
    yield object.name == null
        ? null
        : serializers.serialize(object.name, specifiedType: const FullType.nullable(String));
    yield r'preferences';
    yield object.preferences == null
        ? null
        : serializers.serialize(object.preferences, specifiedType: const FullType.nullable(PreferencesRow));
    yield r'profile';
    yield object.profile == null
        ? null
        : serializers.serialize(object.profile, specifiedType: const FullType.nullable(ProfileRow));
    yield r'birthDate';
    yield object.birthDate == null
        ? null
        : serializers.serialize(object.birthDate, specifiedType: const FullType.nullable(Date));
    yield r'phone';
    yield object.phone == null
        ? null
        : serializers.serialize(object.phone, specifiedType: const FullType.nullable(String));
    if (object.language != null) {
      yield r'language';
      yield serializers.serialize(object.language, specifiedType: const FullType(Language));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    ProfilePatchResponseUser object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ProfilePatchResponseUserBuilder result,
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
        case r'emailVerified':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.emailVerified = valueDes;
          break;
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.name = valueDes;
          break;
        case r'preferences':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(PreferencesRow)) as PreferencesRow?;
          if (valueDes == null) continue;
          result.preferences.replace(valueDes);
          break;
        case r'profile':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(ProfileRow)) as ProfileRow?;
          if (valueDes == null) continue;
          result.profile.replace(valueDes);
          break;
        case r'birthDate':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(Date)) as Date?;
          if (valueDes == null) continue;
          result.birthDate = valueDes;
          break;
        case r'phone':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.phone = valueDes;
          break;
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
  ProfilePatchResponseUser deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ProfilePatchResponseUserBuilder();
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
