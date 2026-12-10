//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'calendar_day_request.g.dart';

/// CalendarDayRequest
///
/// Properties:
/// * [outfitId]
/// * [worn] - Worn that day (today or up to 30 days back); false plans it (today up to 60 days ahead)
@BuiltValue()
abstract class CalendarDayRequest implements Built<CalendarDayRequest, CalendarDayRequestBuilder> {
  @BuiltValueField(wireName: r'outfitId')
  String get outfitId;

  /// Worn that day (today or up to 30 days back); false plans it (today up to 60 days ahead)
  @BuiltValueField(wireName: r'worn')
  bool get worn;

  CalendarDayRequest._();

  factory CalendarDayRequest([void updates(CalendarDayRequestBuilder b)]) = _$CalendarDayRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CalendarDayRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CalendarDayRequest> get serializer => _$CalendarDayRequestSerializer();
}

class _$CalendarDayRequestSerializer implements PrimitiveSerializer<CalendarDayRequest> {
  @override
  final Iterable<Type> types = const [CalendarDayRequest, _$CalendarDayRequest];

  @override
  final String wireName = r'CalendarDayRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CalendarDayRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'outfitId';
    yield serializers.serialize(object.outfitId, specifiedType: const FullType(String));
    yield r'worn';
    yield serializers.serialize(object.worn, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(
    Serializers serializers,
    CalendarDayRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CalendarDayRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'outfitId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.outfitId = valueDes;
          break;
        case r'worn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.worn = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CalendarDayRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CalendarDayRequestBuilder();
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
