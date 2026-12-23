//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'subscription_state.g.dart';

class SubscriptionState extends EnumClass {
  /// none: never had Premium; trial: in the free trial; active: paid Premium running; expired: the last Premium ended by time; refunded: the last Premium was taken back (a refund or the store's revocation).
  @BuiltValueEnumConst(wireName: r'none')
  static const SubscriptionState none = _$none;

  /// none: never had Premium; trial: in the free trial; active: paid Premium running; expired: the last Premium ended by time; refunded: the last Premium was taken back (a refund or the store's revocation).
  @BuiltValueEnumConst(wireName: r'trial')
  static const SubscriptionState trial = _$trial;

  /// none: never had Premium; trial: in the free trial; active: paid Premium running; expired: the last Premium ended by time; refunded: the last Premium was taken back (a refund or the store's revocation).
  @BuiltValueEnumConst(wireName: r'active')
  static const SubscriptionState active = _$active;

  /// none: never had Premium; trial: in the free trial; active: paid Premium running; expired: the last Premium ended by time; refunded: the last Premium was taken back (a refund or the store's revocation).
  @BuiltValueEnumConst(wireName: r'expired')
  static const SubscriptionState expired = _$expired;

  /// none: never had Premium; trial: in the free trial; active: paid Premium running; expired: the last Premium ended by time; refunded: the last Premium was taken back (a refund or the store's revocation).
  @BuiltValueEnumConst(wireName: r'refunded')
  static const SubscriptionState refunded = _$refunded;

  /// none: never had Premium; trial: in the free trial; active: paid Premium running; expired: the last Premium ended by time; refunded: the last Premium was taken back (a refund or the store's revocation).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SubscriptionState unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<SubscriptionState> get serializer => _$subscriptionStateSerializer;

  const SubscriptionState._(String name) : super(name);

  static BuiltSet<SubscriptionState> get values => _$values;
  static SubscriptionState valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class SubscriptionStateMixin = Object with _$SubscriptionStateMixin;
