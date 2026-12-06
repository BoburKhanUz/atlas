//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_maintenance.g.dart';

/// The app's maintenance mode (docs/plan/P0-app-policy.md). While active, every route of a mobile request except the exempt ones is answered 503 MAINTENANCE.
///
/// Properties:
/// * [active] - In force now: enabled, its start (when set) reached and its end (when set) not yet reached.
/// * [message]
/// * [startsAt]
/// * [endsAt]
@BuiltValue()
abstract class AppMaintenance implements Built<AppMaintenance, AppMaintenanceBuilder> {
  /// In force now: enabled, its start (when set) reached and its end (when set) not yet reached.
  @BuiltValueField(wireName: r'active')
  bool get active;

  @BuiltValueField(wireName: r'message')
  String? get message;

  @BuiltValueField(wireName: r'startsAt')
  DateTime? get startsAt;

  @BuiltValueField(wireName: r'endsAt')
  DateTime? get endsAt;

  AppMaintenance._();

  factory AppMaintenance([void updates(AppMaintenanceBuilder b)]) = _$AppMaintenance;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppMaintenanceBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppMaintenance> get serializer => _$AppMaintenanceSerializer();
}

class _$AppMaintenanceSerializer implements PrimitiveSerializer<AppMaintenance> {
  @override
  final Iterable<Type> types = const [AppMaintenance, _$AppMaintenance];

  @override
  final String wireName = r'AppMaintenance';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppMaintenance object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'active';
    yield serializers.serialize(object.active, specifiedType: const FullType(bool));
    yield r'message';
    yield object.message == null
        ? null
        : serializers.serialize(object.message, specifiedType: const FullType.nullable(String));
    yield r'startsAt';
    yield object.startsAt == null
        ? null
        : serializers.serialize(object.startsAt, specifiedType: const FullType.nullable(DateTime));
    yield r'endsAt';
    yield object.endsAt == null
        ? null
        : serializers.serialize(object.endsAt, specifiedType: const FullType.nullable(DateTime));
  }

  @override
  Object serialize(Serializers serializers, AppMaintenance object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppMaintenanceBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'active':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.active = valueDes;
          break;
        case r'message':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.message = valueDes;
          break;
        case r'startsAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.startsAt = valueDes;
          break;
        case r'endsAt':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(DateTime)) as DateTime?;
          if (valueDes == null) continue;
          result.endsAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppMaintenance deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppMaintenanceBuilder();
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
