//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/purchase_check_summary.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_list_response.g.dart';

/// PurchaseCheckListResponse
///
/// Properties:
/// * [checks]
/// * [remainingToday] - How many more checks the user can start this Tashkent day, by their tier's daily limit; whatever the feature switch says. Absent when it could not be read and from servers older than this field.
@BuiltValue()
abstract class PurchaseCheckListResponse implements Built<PurchaseCheckListResponse, PurchaseCheckListResponseBuilder> {
  @BuiltValueField(wireName: r'checks')
  BuiltList<PurchaseCheckSummary> get checks;

  /// How many more checks the user can start this Tashkent day, by their tier's daily limit; whatever the feature switch says. Absent when it could not be read and from servers older than this field.
  @BuiltValueField(wireName: r'remainingToday')
  int? get remainingToday;

  PurchaseCheckListResponse._();

  factory PurchaseCheckListResponse([void updates(PurchaseCheckListResponseBuilder b)]) = _$PurchaseCheckListResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckListResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckListResponse> get serializer => _$PurchaseCheckListResponseSerializer();
}

class _$PurchaseCheckListResponseSerializer implements PrimitiveSerializer<PurchaseCheckListResponse> {
  @override
  final Iterable<Type> types = const [PurchaseCheckListResponse, _$PurchaseCheckListResponse];

  @override
  final String wireName = r'PurchaseCheckListResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckListResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'checks';
    yield serializers.serialize(
      object.checks,
      specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckSummary)]),
    );
    if (object.remainingToday != null) {
      yield r'remainingToday';
      yield serializers.serialize(object.remainingToday, specifiedType: const FullType(int));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckListResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckListResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'checks':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PurchaseCheckSummary)]),
          ) as BuiltList<PurchaseCheckSummary>;
          result.checks.replace(valueDes);
          break;
        case r'remainingToday':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.remainingToday = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckListResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckListResponseBuilder();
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
