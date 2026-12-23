// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'restore_purchases_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$RestorePurchasesResponse extends RestorePurchasesResponse {
  @override
  final SubscriptionEntitlement subscription;
  @override
  final int restored;
  @override
  final int skipped;

  factory _$RestorePurchasesResponse([void Function(RestorePurchasesResponseBuilder)? updates]) =>
      (RestorePurchasesResponseBuilder()..update(updates))._build();

  _$RestorePurchasesResponse._({required this.subscription, required this.restored, required this.skipped}) : super._();
  @override
  RestorePurchasesResponse rebuild(void Function(RestorePurchasesResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  RestorePurchasesResponseBuilder toBuilder() => RestorePurchasesResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RestorePurchasesResponse &&
        subscription == other.subscription &&
        restored == other.restored &&
        skipped == other.skipped;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, subscription.hashCode);
    _$hash = $jc(_$hash, restored.hashCode);
    _$hash = $jc(_$hash, skipped.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'RestorePurchasesResponse')
          ..add('subscription', subscription)
          ..add('restored', restored)
          ..add('skipped', skipped))
        .toString();
  }
}

class RestorePurchasesResponseBuilder implements Builder<RestorePurchasesResponse, RestorePurchasesResponseBuilder> {
  _$RestorePurchasesResponse? _$v;

  SubscriptionEntitlementBuilder? _subscription;
  SubscriptionEntitlementBuilder get subscription => _$this._subscription ??= SubscriptionEntitlementBuilder();
  set subscription(SubscriptionEntitlementBuilder? subscription) => _$this._subscription = subscription;

  int? _restored;
  int? get restored => _$this._restored;
  set restored(int? restored) => _$this._restored = restored;

  int? _skipped;
  int? get skipped => _$this._skipped;
  set skipped(int? skipped) => _$this._skipped = skipped;

  RestorePurchasesResponseBuilder() {
    RestorePurchasesResponse._defaults(this);
  }

  RestorePurchasesResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _subscription = $v.subscription.toBuilder();
      _restored = $v.restored;
      _skipped = $v.skipped;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RestorePurchasesResponse other) {
    _$v = other as _$RestorePurchasesResponse;
  }

  @override
  void update(void Function(RestorePurchasesResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RestorePurchasesResponse build() => _build();

  _$RestorePurchasesResponse _build() {
    _$RestorePurchasesResponse _$result;
    try {
      _$result =
          _$v ??
          _$RestorePurchasesResponse._(
            subscription: subscription.build(),
            restored: BuiltValueNullFieldError.checkNotNull(restored, r'RestorePurchasesResponse', 'restored'),
            skipped: BuiltValueNullFieldError.checkNotNull(skipped, r'RestorePurchasesResponse', 'skipped'),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'subscription';
        subscription.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'RestorePurchasesResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
