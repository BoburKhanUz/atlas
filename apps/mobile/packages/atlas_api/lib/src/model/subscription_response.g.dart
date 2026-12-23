// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SubscriptionResponse extends SubscriptionResponse {
  @override
  final SubscriptionEntitlement subscription;

  factory _$SubscriptionResponse([void Function(SubscriptionResponseBuilder)? updates]) =>
      (SubscriptionResponseBuilder()..update(updates))._build();

  _$SubscriptionResponse._({required this.subscription}) : super._();
  @override
  SubscriptionResponse rebuild(void Function(SubscriptionResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  SubscriptionResponseBuilder toBuilder() => SubscriptionResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SubscriptionResponse && subscription == other.subscription;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, subscription.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SubscriptionResponse')..add('subscription', subscription)).toString();
  }
}

class SubscriptionResponseBuilder implements Builder<SubscriptionResponse, SubscriptionResponseBuilder> {
  _$SubscriptionResponse? _$v;

  SubscriptionEntitlementBuilder? _subscription;
  SubscriptionEntitlementBuilder get subscription => _$this._subscription ??= SubscriptionEntitlementBuilder();
  set subscription(SubscriptionEntitlementBuilder? subscription) => _$this._subscription = subscription;

  SubscriptionResponseBuilder() {
    SubscriptionResponse._defaults(this);
  }

  SubscriptionResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _subscription = $v.subscription.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SubscriptionResponse other) {
    _$v = other as _$SubscriptionResponse;
  }

  @override
  void update(void Function(SubscriptionResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SubscriptionResponse build() => _build();

  _$SubscriptionResponse _build() {
    _$SubscriptionResponse _$result;
    try {
      _$result = _$v ?? _$SubscriptionResponse._(subscription: subscription.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'subscription';
        subscription.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SubscriptionResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
