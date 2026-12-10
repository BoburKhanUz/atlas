//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/date.dart';
import 'package:atlas_api/src/model/outfit_summary.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'calendar_day.g.dart';

/// CalendarDay
///
/// Properties:
/// * [date] - The day, YYYY-MM-DD
/// * [worn] - The outfit was worn that day (false: planned)
/// * [outfit]
@BuiltValue()
abstract class CalendarDay implements Built<CalendarDay, CalendarDayBuilder> {
  /// The day, YYYY-MM-DD
  @BuiltValueField(wireName: r'date')
  Date get date;

  /// The outfit was worn that day (false: planned)
  @BuiltValueField(wireName: r'worn')
  bool get worn;

  @BuiltValueField(wireName: r'outfit')
  OutfitSummary get outfit;

  CalendarDay._();

  factory CalendarDay([void updates(CalendarDayBuilder b)]) = _$CalendarDay;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CalendarDayBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CalendarDay> get serializer => _$CalendarDaySerializer();
}

class _$CalendarDaySerializer implements PrimitiveSerializer<CalendarDay> {
  @override
  final Iterable<Type> types = const [CalendarDay, _$CalendarDay];

  @override
  final String wireName = r'CalendarDay';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CalendarDay object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'date';
    yield serializers.serialize(object.date, specifiedType: const FullType(Date));
    yield r'worn';
    yield serializers.serialize(object.worn, specifiedType: const FullType(bool));
    yield r'outfit';
    yield serializers.serialize(object.outfit, specifiedType: const FullType(OutfitSummary));
  }

  @override
  Object serialize(Serializers serializers, CalendarDay object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CalendarDayBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'date':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(Date)) as Date;
          result.date = valueDes;
          break;
        case r'worn':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.worn = valueDes;
          break;
        case r'outfit':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(OutfitSummary)) as OutfitSummary;
          result.outfit.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CalendarDay deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = CalendarDayBuilder();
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
