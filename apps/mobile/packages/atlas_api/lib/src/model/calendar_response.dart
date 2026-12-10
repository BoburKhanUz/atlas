//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/calendar_day.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'calendar_response.g.dart';

/// CalendarResponse
///
/// Properties:
/// * [days]
@BuiltValue()
abstract class CalendarResponse implements Built<CalendarResponse, CalendarResponseBuilder> {
  @BuiltValueField(wireName: r'days')
  BuiltList<CalendarDay> get days;

  CalendarResponse._();

  factory CalendarResponse([void updates(CalendarResponseBuilder b)]) = _$CalendarResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CalendarResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CalendarResponse> get serializer => _$CalendarResponseSerializer();
}

class _$CalendarResponseSerializer implements PrimitiveSerializer<CalendarResponse> {
  @override
  final Iterable<Type> types = const [CalendarResponse, _$CalendarResponse];

  @override
  final String wireName = r'CalendarResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CalendarResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'days';
    yield serializers.serialize(object.days, specifiedType: const FullType(BuiltList, [FullType(CalendarDay)]));
  }

  @override
  Object serialize(Serializers serializers, CalendarResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CalendarResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'days':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(CalendarDay)]),
          ) as BuiltList<CalendarDay>;
          result.days.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CalendarResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CalendarResponseBuilder();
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
