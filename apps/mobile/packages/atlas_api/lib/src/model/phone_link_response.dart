//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'phone_link_response.g.dart';

/// PhoneLinkResponse
///
/// Properties:
/// * [phone] - The number now linked to the account.
@BuiltValue()
abstract class PhoneLinkResponse implements Built<PhoneLinkResponse, PhoneLinkResponseBuilder> {
  /// The number now linked to the account.
  @BuiltValueField(wireName: r'phone')
  String get phone;

  PhoneLinkResponse._();

  factory PhoneLinkResponse([void updates(PhoneLinkResponseBuilder b)]) = _$PhoneLinkResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PhoneLinkResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PhoneLinkResponse> get serializer => _$PhoneLinkResponseSerializer();
}

class _$PhoneLinkResponseSerializer implements PrimitiveSerializer<PhoneLinkResponse> {
  @override
  final Iterable<Type> types = const [PhoneLinkResponse, _$PhoneLinkResponse];

  @override
  final String wireName = r'PhoneLinkResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PhoneLinkResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'phone';
    yield serializers.serialize(object.phone, specifiedType: const FullType(String));
  }

  @override
  Object serialize(Serializers serializers, PhoneLinkResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PhoneLinkResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'phone':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.phone = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PhoneLinkResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PhoneLinkResponseBuilder();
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
