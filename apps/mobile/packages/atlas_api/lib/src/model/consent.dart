//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/consent_kind.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'consent.g.dart';

/// Consent
///
/// Properties:
/// * [kind]
/// * [granted] - In force now: given, not withdrawn, and to legal texts that still count (a consent lapses with their version, as the acceptance of the texts does)
/// * [version]
/// * [grantedAt]
/// * [withdrawnAt]
@BuiltValue()
abstract class Consent implements Built<Consent, ConsentBuilder> {
  @BuiltValueField(wireName: r'kind')
  ConsentKind get kind;
  // enum kindEnum {  ai_processing,  cross_border,  };

  /// In force now: given, not withdrawn, and to legal texts that still count (a consent lapses with their version, as the acceptance of the texts does)
  @BuiltValueField(wireName: r'granted')
  bool get granted;

  @BuiltValueField(wireName: r'version')
  String? get version;

  @BuiltValueField(wireName: r'grantedAt')
  DateTime? get grantedAt;

  @BuiltValueField(wireName: r'withdrawnAt')
  DateTime? get withdrawnAt;

  Consent._();

  factory Consent([void updates(ConsentBuilder b)]) = _$Consent;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ConsentBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<Consent> get serializer => _$ConsentSerializer();
}

class _$ConsentSerializer implements PrimitiveSerializer<Consent> {
  @override
  final Iterable<Type> types = const [Consent, _$Consent];

  @override
  final String wireName = r'Consent';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    Consent object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'kind';
    yield serializers.serialize(object.kind, specifiedType: const FullType(ConsentKind));
    yield r'granted';
    yield serializers.serialize(object.granted, specifiedType: const FullType(bool));
    yield r'version';
    yield object.version == null
        ? null
        : serializers.serialize(object.version, specifiedType: const FullType.nullable(String));
    yield r'grantedAt';
    yield object.grantedAt == null
        ? null
        : serializers.serialize(object.grantedAt, specifiedType: const FullType.nullable(DateTime));
    yield r'withdrawnAt';
    yield object.withdrawnAt == null
        ? null
        : serializers.serialize(object.withdrawnAt, specifiedType: const FullType.nullable(DateTime));
  }

  @override
  Object serialize(Serializers serializers, Consent object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ConsentBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'kind':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(ConsentKind)) as ConsentKind;
          result.kind = valueDes;
          break;
        case r'granted':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.granted = valueDes;
          break;
        case r'version':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.version = valueDes;
          break;
        case r'grantedAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.grantedAt = valueDes;
          break;
        case r'withdrawnAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.withdrawnAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  Consent deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = ConsentBuilder();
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
