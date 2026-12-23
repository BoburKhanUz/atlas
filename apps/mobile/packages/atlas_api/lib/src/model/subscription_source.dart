//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'subscription_source.g.dart';

class SubscriptionSource extends EnumClass {
  /// What gave the Premium: the free trial, a website payment (Click, Payme) or a store subscription.
  @BuiltValueEnumConst(wireName: r'trial')
  static const SubscriptionSource trial = _$trial;

  /// What gave the Premium: the free trial, a website payment (Click, Payme) or a store subscription.
  @BuiltValueEnumConst(wireName: r'click')
  static const SubscriptionSource click = _$click;

  /// What gave the Premium: the free trial, a website payment (Click, Payme) or a store subscription.
  @BuiltValueEnumConst(wireName: r'payme')
  static const SubscriptionSource payme = _$payme;

  /// What gave the Premium: the free trial, a website payment (Click, Payme) or a store subscription.
  @BuiltValueEnumConst(wireName: r'google_play')
  static const SubscriptionSource googlePlay = _$googlePlay;

  /// What gave the Premium: the free trial, a website payment (Click, Payme) or a store subscription.
  @BuiltValueEnumConst(wireName: r'app_store')
  static const SubscriptionSource appStore = _$appStore;

  /// What gave the Premium: the free trial, a website payment (Click, Payme) or a store subscription.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SubscriptionSource unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<SubscriptionSource> get serializer => _$subscriptionSourceSerializer;

  const SubscriptionSource._(String name) : super(name);

  static BuiltSet<SubscriptionSource> get values => _$values;
  static SubscriptionSource valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class SubscriptionSourceMixin = Object with _$SubscriptionSourceMixin;
