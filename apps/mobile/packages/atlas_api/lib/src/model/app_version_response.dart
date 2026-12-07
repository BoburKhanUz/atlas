//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/app_features.dart';
import 'package:atlas_api/src/model/app_maintenance.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'app_version_response.g.dart';

/// The version policy for the platform the request names (X-Lookly-Platform: android | ios) and the maintenance mode. Only minimumVersion is required: a server without the P0 policy answers {\"minimumVersion\": ...} alone, and an app must read that as no released version, no store link from the server and no maintenance; this server always sends every field.
///
/// Properties:
/// * [minimumVersion]
/// * [latestVersion]
/// * [latestBuild]
/// * [releaseNotes]
/// * [storeUrl]
/// * [maintenance] - The maintenance mode; absent from a server without it (read as not active).
/// * [features] - The sections switched on; absent from a server without them (read as all on). This server always sends it.
@BuiltValue()
abstract class AppVersionResponse implements Built<AppVersionResponse, AppVersionResponseBuilder> {
  @BuiltValueField(wireName: r'minimumVersion')
  String? get minimumVersion;

  @BuiltValueField(wireName: r'latestVersion')
  String? get latestVersion;

  @BuiltValueField(wireName: r'latestBuild')
  int? get latestBuild;

  @BuiltValueField(wireName: r'releaseNotes')
  String? get releaseNotes;

  @BuiltValueField(wireName: r'storeUrl')
  String? get storeUrl;

  /// The maintenance mode; absent from a server without it (read as not active).
  @BuiltValueField(wireName: r'maintenance')
  AppMaintenance? get maintenance;

  /// The sections switched on; absent from a server without them (read as all on). This server always sends it.
  @BuiltValueField(wireName: r'features')
  AppFeatures? get features;

  AppVersionResponse._();

  factory AppVersionResponse([void updates(AppVersionResponseBuilder b)]) = _$AppVersionResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AppVersionResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AppVersionResponse> get serializer => _$AppVersionResponseSerializer();
}

class _$AppVersionResponseSerializer implements PrimitiveSerializer<AppVersionResponse> {
  @override
  final Iterable<Type> types = const [AppVersionResponse, _$AppVersionResponse];

  @override
  final String wireName = r'AppVersionResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AppVersionResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'minimumVersion';
    yield object.minimumVersion == null
        ? null
        : serializers.serialize(object.minimumVersion, specifiedType: const FullType.nullable(String));
    if (object.latestVersion != null) {
      yield r'latestVersion';
      yield serializers.serialize(object.latestVersion, specifiedType: const FullType.nullable(String));
    }
    if (object.latestBuild != null) {
      yield r'latestBuild';
      yield serializers.serialize(object.latestBuild, specifiedType: const FullType.nullable(int));
    }
    if (object.releaseNotes != null) {
      yield r'releaseNotes';
      yield serializers.serialize(object.releaseNotes, specifiedType: const FullType.nullable(String));
    }
    if (object.storeUrl != null) {
      yield r'storeUrl';
      yield serializers.serialize(object.storeUrl, specifiedType: const FullType.nullable(String));
    }
    if (object.maintenance != null) {
      yield r'maintenance';
      yield serializers.serialize(object.maintenance, specifiedType: const FullType(AppMaintenance));
    }
    if (object.features != null) {
      yield r'features';
      yield serializers.serialize(object.features, specifiedType: const FullType(AppFeatures));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    AppVersionResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AppVersionResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'minimumVersion':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.minimumVersion = valueDes;
          break;
        case r'latestVersion':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.latestVersion = valueDes;
          break;
        case r'latestBuild':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.latestBuild = valueDes;
          break;
        case r'releaseNotes':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.releaseNotes = valueDes;
          break;
        case r'storeUrl':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.storeUrl = valueDes;
          break;
        case r'maintenance':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(AppMaintenance)) as AppMaintenance;
          result.maintenance.replace(valueDes);
          break;
        case r'features':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(AppFeatures)) as AppFeatures;
          result.features.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AppVersionResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AppVersionResponseBuilder();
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
