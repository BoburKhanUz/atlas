// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'restore_purchase.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$RestorePurchase extends RestorePurchase {
  @override
  final String? productId;
  @override
  final String? purchaseToken;
  @override
  final String? signedTransaction;

  factory _$RestorePurchase([void Function(RestorePurchaseBuilder)? updates]) =>
      (RestorePurchaseBuilder()..update(updates))._build();

  _$RestorePurchase._({this.productId, this.purchaseToken, this.signedTransaction}) : super._();
  @override
  RestorePurchase rebuild(void Function(RestorePurchaseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  RestorePurchaseBuilder toBuilder() => RestorePurchaseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RestorePurchase &&
        productId == other.productId &&
        purchaseToken == other.purchaseToken &&
        signedTransaction == other.signedTransaction;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, productId.hashCode);
    _$hash = $jc(_$hash, purchaseToken.hashCode);
    _$hash = $jc(_$hash, signedTransaction.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'RestorePurchase')
          ..add('productId', productId)
          ..add('purchaseToken', purchaseToken)
          ..add('signedTransaction', signedTransaction))
        .toString();
  }
}

class RestorePurchaseBuilder implements Builder<RestorePurchase, RestorePurchaseBuilder> {
  _$RestorePurchase? _$v;

  String? _productId;
  String? get productId => _$this._productId;
  set productId(String? productId) => _$this._productId = productId;

  String? _purchaseToken;
  String? get purchaseToken => _$this._purchaseToken;
  set purchaseToken(String? purchaseToken) => _$this._purchaseToken = purchaseToken;

  String? _signedTransaction;
  String? get signedTransaction => _$this._signedTransaction;
  set signedTransaction(String? signedTransaction) => _$this._signedTransaction = signedTransaction;

  RestorePurchaseBuilder() {
    RestorePurchase._defaults(this);
  }

  RestorePurchaseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _productId = $v.productId;
      _purchaseToken = $v.purchaseToken;
      _signedTransaction = $v.signedTransaction;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RestorePurchase other) {
    _$v = other as _$RestorePurchase;
  }

  @override
  void update(void Function(RestorePurchaseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RestorePurchase build() => _build();

  _$RestorePurchase _build() {
    final _$result =
        _$v ??
        _$RestorePurchase._(productId: productId, purchaseToken: purchaseToken, signedTransaction: signedTransaction);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
