// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'google_purchase_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$GooglePurchaseRequest extends GooglePurchaseRequest {
  @override
  final String productId;
  @override
  final String purchaseToken;

  factory _$GooglePurchaseRequest([void Function(GooglePurchaseRequestBuilder)? updates]) =>
      (GooglePurchaseRequestBuilder()..update(updates))._build();

  _$GooglePurchaseRequest._({required this.productId, required this.purchaseToken}) : super._();
  @override
  GooglePurchaseRequest rebuild(void Function(GooglePurchaseRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  GooglePurchaseRequestBuilder toBuilder() => GooglePurchaseRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is GooglePurchaseRequest && productId == other.productId && purchaseToken == other.purchaseToken;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, productId.hashCode);
    _$hash = $jc(_$hash, purchaseToken.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'GooglePurchaseRequest')
          ..add('productId', productId)
          ..add('purchaseToken', purchaseToken))
        .toString();
  }
}

class GooglePurchaseRequestBuilder implements Builder<GooglePurchaseRequest, GooglePurchaseRequestBuilder> {
  _$GooglePurchaseRequest? _$v;

  String? _productId;
  String? get productId => _$this._productId;
  set productId(String? productId) => _$this._productId = productId;

  String? _purchaseToken;
  String? get purchaseToken => _$this._purchaseToken;
  set purchaseToken(String? purchaseToken) => _$this._purchaseToken = purchaseToken;

  GooglePurchaseRequestBuilder() {
    GooglePurchaseRequest._defaults(this);
  }

  GooglePurchaseRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _productId = $v.productId;
      _purchaseToken = $v.purchaseToken;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(GooglePurchaseRequest other) {
    _$v = other as _$GooglePurchaseRequest;
  }

  @override
  void update(void Function(GooglePurchaseRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  GooglePurchaseRequest build() => _build();

  _$GooglePurchaseRequest _build() {
    final _$result =
        _$v ??
        _$GooglePurchaseRequest._(
          productId: BuiltValueNullFieldError.checkNotNull(productId, r'GooglePurchaseRequest', 'productId'),
          purchaseToken: BuiltValueNullFieldError.checkNotNull(
            purchaseToken,
            r'GooglePurchaseRequest',
            'purchaseToken',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
