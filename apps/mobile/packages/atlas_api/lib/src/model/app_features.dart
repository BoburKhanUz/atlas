//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_features.g.dart';

/// The sections the owner has switched on (P1.4). An app shows a switched-off section in place with the message “Bu bo‘lim vaqtincha ishlamayapti” and its action disabled.
///
/// Properties:
/// * [stylist] - The stylist chat takes new messages.
/// * [colorProfile] - The colour profile can be used: the owner switched it on and the server allows it. Off, making or reading one is refused with FEATURE_DISABLED and nothing uses a saved one; deleting it still works.
/// * [smsSignIn] - Sign-in with a phone number and an SMS code, and linking a number in the profile, are available (the owner switched them on and the server has an SMS provider). Absent (older servers): off.
/// * [telegramSignIn] - Sign-in through the Telegram bot is available on the request's platform (X-Lookly-Platform): the owner switched it on, for iOS with a switch of its own, and the bot is connected and its webhook works. Absent (older servers): off.
/// * [emailSignIn] - Sign-in with an e-mail address and an e-mailed code, and linking an address in the profile, are available (the server can send mail). Absent (older servers): off.
/// * [emailVerification] - Registration asks for a code e-mailed to the address (the owner switched it on and the server can send mail). Absent (older servers): off.
/// * [buyingAdvisor] - The buying advisor (Xarid maslahati) takes new checks: its switch is on and the vision AI is not switched off. Off hides its entry points (existing checks stay readable and deletable). Absent (older servers): off.
/// * [telegramNotifications] - A Telegram account can be linked in the profile and the bot sends notifications: the owner switched them on, and the bot is connected and its webhook works. Independent of telegramSignIn. Absent (older servers): off.
/// * [demoSignIn] - The store reviewers' sign-in to a demo account (POST /api/v1/auth/demo/login) is open: the owner switched it on. Absent (older servers): off.
@BuiltValue()
abstract class AppFeatures implements Built<AppFeatures, AppFeaturesBuilder> {
  /// The stylist chat takes new messages.
  @BuiltValueField(wireName: r'stylist')
  bool get stylist;

  /// The colour profile can be used: the owner switched it on and the server allows it. Off, making or reading one is refused with FEATURE_DISABLED and nothing uses a saved one; deleting it still works.
  @BuiltValueField(wireName: r'colorProfile')
  bool get colorProfile;

  /// Sign-in with a phone number and an SMS code, and linking a number in the profile, are available (the owner switched them on and the server has an SMS provider). Absent (older servers): off.
  @BuiltValueField(wireName: r'smsSignIn')
  bool? get smsSignIn;

  /// Sign-in through the Telegram bot is available on the request's platform (X-Lookly-Platform): the owner switched it on, for iOS with a switch of its own, and the bot is connected and its webhook works. Absent (older servers): off.
  @BuiltValueField(wireName: r'telegramSignIn')
  bool? get telegramSignIn;

  /// Sign-in with an e-mail address and an e-mailed code, and linking an address in the profile, are available (the server can send mail). Absent (older servers): off.
  @BuiltValueField(wireName: r'emailSignIn')
  bool? get emailSignIn;

  /// Registration asks for a code e-mailed to the address (the owner switched it on and the server can send mail). Absent (older servers): off.
  @BuiltValueField(wireName: r'emailVerification')
  bool? get emailVerification;

  /// The buying advisor (Xarid maslahati) takes new checks: its switch is on and the vision AI is not switched off. Off hides its entry points (existing checks stay readable and deletable). Absent (older servers): off.
  @BuiltValueField(wireName: r'buyingAdvisor')
  bool? get buyingAdvisor;

  /// A Telegram account can be linked in the profile and the bot sends notifications: the owner switched them on, and the bot is connected and its webhook works. Independent of telegramSignIn. Absent (older servers): off.
  @BuiltValueField(wireName: r'telegramNotifications')
  bool? get telegramNotifications;

  /// The store reviewers' sign-in to a demo account (POST /api/v1/auth/demo/login) is open: the owner switched it on. Absent (older servers): off.
  @BuiltValueField(wireName: r'demoSignIn')
  bool? get demoSignIn;

  AppFeatures._();

  factory AppFeatures([void updates(AppFeaturesBuilder b)]) = _$AppFeatures;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppFeaturesBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppFeatures> get serializer => _$AppFeaturesSerializer();
}

class _$AppFeaturesSerializer implements PrimitiveSerializer<AppFeatures> {
  @override
  final Iterable<Type> types = const [AppFeatures, _$AppFeatures];

  @override
  final String wireName = r'AppFeatures';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppFeatures object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'stylist';
    yield serializers.serialize(object.stylist, specifiedType: const FullType(bool));
    yield r'colorProfile';
    yield serializers.serialize(object.colorProfile, specifiedType: const FullType(bool));
    if (object.smsSignIn != null) {
      yield r'smsSignIn';
      yield serializers.serialize(object.smsSignIn, specifiedType: const FullType(bool));
    }
    if (object.telegramSignIn != null) {
      yield r'telegramSignIn';
      yield serializers.serialize(object.telegramSignIn, specifiedType: const FullType(bool));
    }
    if (object.emailSignIn != null) {
      yield r'emailSignIn';
      yield serializers.serialize(object.emailSignIn, specifiedType: const FullType(bool));
    }
    if (object.emailVerification != null) {
      yield r'emailVerification';
      yield serializers.serialize(object.emailVerification, specifiedType: const FullType(bool));
    }
    if (object.buyingAdvisor != null) {
      yield r'buyingAdvisor';
      yield serializers.serialize(object.buyingAdvisor, specifiedType: const FullType(bool));
    }
    if (object.telegramNotifications != null) {
      yield r'telegramNotifications';
      yield serializers.serialize(object.telegramNotifications, specifiedType: const FullType(bool));
    }
    if (object.demoSignIn != null) {
      yield r'demoSignIn';
      yield serializers.serialize(object.demoSignIn, specifiedType: const FullType(bool));
    }
  }

  @override
  Object serialize(Serializers serializers, AppFeatures object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppFeaturesBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'stylist':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.stylist = valueDes;
          break;
        case r'colorProfile':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.colorProfile = valueDes;
          break;
        case r'smsSignIn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.smsSignIn = valueDes;
          break;
        case r'telegramSignIn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.telegramSignIn = valueDes;
          break;
        case r'emailSignIn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.emailSignIn = valueDes;
          break;
        case r'emailVerification':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.emailVerification = valueDes;
          break;
        case r'buyingAdvisor':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.buyingAdvisor = valueDes;
          break;
        case r'telegramNotifications':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.telegramNotifications = valueDes;
          break;
        case r'demoSignIn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.demoSignIn = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppFeatures deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = AppFeaturesBuilder();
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
