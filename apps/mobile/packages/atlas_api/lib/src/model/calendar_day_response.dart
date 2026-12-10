//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/calendar_day.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'calendar_day_response.g.dart';

/// CalendarDayResponse
///
/// Properties:
/// * [day]
@BuiltValue()
abstract class CalendarDayResponse implements Built<CalendarDayResponse, CalendarDayResponseBuilder> {
  @BuiltValueField(wireName: r'day')
  CalendarDay get day;

  CalendarDayResponse._();

  factory CalendarDayResponse([void updates(CalendarDayResponseBuilder b)]) = _$CalendarDayResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CalendarDayResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CalendarDayResponse> get serializer => _$CalendarDayResponseSerializer();
}

class _$CalendarDayResponseSerializer implements PrimitiveSerializer<CalendarDayResponse> {
  @override
  final Iterable<Type> types = const [CalendarDayResponse, _$CalendarDayResponse];

  @override
  final String wireName = r'CalendarDayResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CalendarDayResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'day';
    yield serializers.serialize(object.day, specifiedType: const FullType(CalendarDay));
  }

  @override
  Object serialize(
    Serializers serializers,
    CalendarDayResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CalendarDayResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'day':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(CalendarDay)) as CalendarDay;
          result.day.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CalendarDayResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CalendarDayResponseBuilder();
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
