//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'consent_change_request.g.dart';

/// ConsentChangeRequest
///
/// Properties:
/// * [granted] - true gives the consent, false withdraws it. Giving one already given to this version, or withdrawing one that is not given, changes nothing.
/// * [acceptedLegalVersion] - The `version` from GET /api/v1/legal the user saw. Required, and the current one, when `granted` is true; not read otherwise.
@BuiltValue()
abstract class ConsentChangeRequest implements Built<ConsentChangeRequest, ConsentChangeRequestBuilder> {
  /// true gives the consent, false withdraws it. Giving one already given to this version, or withdrawing one that is not given, changes nothing.
  @BuiltValueField(wireName: r'granted')
  bool get granted;

  /// The `version` from GET /api/v1/legal the user saw. Required, and the current one, when `granted` is true; not read otherwise.
  @BuiltValueField(wireName: r'acceptedLegalVersion')
  String? get acceptedLegalVersion;

  ConsentChangeRequest._();

  factory ConsentChangeRequest([void updates(ConsentChangeRequestBuilder b)]) = _$ConsentChangeRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ConsentChangeRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ConsentChangeRequest> get serializer => _$ConsentChangeRequestSerializer();
}

class _$ConsentChangeRequestSerializer implements PrimitiveSerializer<ConsentChangeRequest> {
  @override
  final Iterable<Type> types = const [ConsentChangeRequest, _$ConsentChangeRequest];

  @override
  final String wireName = r'ConsentChangeRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ConsentChangeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'granted';
    yield serializers.serialize(object.granted, specifiedType: const FullType(bool));
    if (object.acceptedLegalVersion != null) {
      yield r'acceptedLegalVersion';
      yield serializers.serialize(object.acceptedLegalVersion, specifiedType: const FullType(String));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    ConsentChangeRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ConsentChangeRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'granted':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.granted = valueDes;
          break;
        case r'acceptedLegalVersion':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.acceptedLegalVersion = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ConsentChangeRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ConsentChangeRequestBuilder();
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
