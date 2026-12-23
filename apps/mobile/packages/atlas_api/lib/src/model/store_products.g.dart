// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'store_products.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$StoreProducts extends StoreProducts {
  @override
  final String googlePlaySubscriptionId;
  @override
  final StorePlanIds googlePlayBasePlans;
  @override
  final StorePlanIds appStoreProductIds;

  factory _$StoreProducts([void Function(StoreProductsBuilder)? updates]) =>
      (StoreProductsBuilder()..update(updates))._build();

  _$StoreProducts._({
    required this.googlePlaySubscriptionId,
    required this.googlePlayBasePlans,
    required this.appStoreProductIds,
  }) : super._();
  @override
  StoreProducts rebuild(void Function(StoreProductsBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  StoreProductsBuilder toBuilder() => StoreProductsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StoreProducts &&
        googlePlaySubscriptionId == other.googlePlaySubscriptionId &&
        googlePlayBasePlans == other.googlePlayBasePlans &&
        appStoreProductIds == other.appStoreProductIds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, googlePlaySubscriptionId.hashCode);
    _$hash = $jc(_$hash, googlePlayBasePlans.hashCode);
    _$hash = $jc(_$hash, appStoreProductIds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StoreProducts')
          ..add('googlePlaySubscriptionId', googlePlaySubscriptionId)
          ..add('googlePlayBasePlans', googlePlayBasePlans)
          ..add('appStoreProductIds', appStoreProductIds))
        .toString();
  }
}

class StoreProductsBuilder implements Builder<StoreProducts, StoreProductsBuilder> {
  _$StoreProducts? _$v;

  String? _googlePlaySubscriptionId;
  String? get googlePlaySubscriptionId => _$this._googlePlaySubscriptionId;
  set googlePlaySubscriptionId(String? googlePlaySubscriptionId) =>
      _$this._googlePlaySubscriptionId = googlePlaySubscriptionId;

  StorePlanIdsBuilder? _googlePlayBasePlans;
  StorePlanIdsBuilder get googlePlayBasePlans => _$this._googlePlayBasePlans ??= StorePlanIdsBuilder();
  set googlePlayBasePlans(StorePlanIdsBuilder? googlePlayBasePlans) =>
      _$this._googlePlayBasePlans = googlePlayBasePlans;

  StorePlanIdsBuilder? _appStoreProductIds;
  StorePlanIdsBuilder get appStoreProductIds => _$this._appStoreProductIds ??= StorePlanIdsBuilder();
  set appStoreProductIds(StorePlanIdsBuilder? appStoreProductIds) => _$this._appStoreProductIds = appStoreProductIds;

  StoreProductsBuilder() {
    StoreProducts._defaults(this);
  }

  StoreProductsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _googlePlaySubscriptionId = $v.googlePlaySubscriptionId;
      _googlePlayBasePlans = $v.googlePlayBasePlans.toBuilder();
      _appStoreProductIds = $v.appStoreProductIds.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StoreProducts other) {
    _$v = other as _$StoreProducts;
  }

  @override
  void update(void Function(StoreProductsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StoreProducts build() => _build();

  _$StoreProducts _build() {
    _$StoreProducts _$result;
    try {
      _$result =
          _$v ??
          _$StoreProducts._(
            googlePlaySubscriptionId: BuiltValueNullFieldError.checkNotNull(
              googlePlaySubscriptionId,
              r'StoreProducts',
              'googlePlaySubscriptionId',
            ),
            googlePlayBasePlans: googlePlayBasePlans.build(),
            appStoreProductIds: appStoreProductIds.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'googlePlayBasePlans';
        googlePlayBasePlans.build();
        _$failedField = 'appStoreProductIds';
        appStoreProductIds.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'StoreProducts', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
