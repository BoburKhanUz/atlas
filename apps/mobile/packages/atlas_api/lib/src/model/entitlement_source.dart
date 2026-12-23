//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'entitlement_source.g.dart';

class EntitlementSource extends EnumClass {
  /// What gave the Premium, as the app sees it: the free trial, a payment on the website (the app is not told how it was paid), or a store subscription.
  @BuiltValueEnumConst(wireName: r'trial')
  static const EntitlementSource trial = _$trial;

  /// What gave the Premium, as the app sees it: the free trial, a payment on the website (the app is not told how it was paid), or a store subscription.
  @BuiltValueEnumConst(wireName: r'website')
  static const EntitlementSource website = _$website;

  /// What gave the Premium, as the app sees it: the free trial, a payment on the website (the app is not told how it was paid), or a store subscription.
  @BuiltValueEnumConst(wireName: r'google_play')
  static const EntitlementSource googlePlay = _$googlePlay;

  /// What gave the Premium, as the app sees it: the free trial, a payment on the website (the app is not told how it was paid), or a store subscription.
  @BuiltValueEnumConst(wireName: r'app_store')
  static const EntitlementSource appStore = _$appStore;

  /// What gave the Premium, as the app sees it: the free trial, a payment on the website (the app is not told how it was paid), or a store subscription.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const EntitlementSource unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<EntitlementSource> get serializer => _$entitlementSourceSerializer;

  const EntitlementSource._(String name) : super(name);

  static BuiltSet<EntitlementSource> get values => _$values;
  static EntitlementSource valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class EntitlementSourceMixin = Object with _$EntitlementSourceMixin;
