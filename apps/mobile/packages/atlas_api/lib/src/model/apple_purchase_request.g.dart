// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'apple_purchase_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ApplePurchaseRequest extends ApplePurchaseRequest {
  @override
  final String signedTransaction;

  factory _$ApplePurchaseRequest([void Function(ApplePurchaseRequestBuilder)? updates]) =>
      (ApplePurchaseRequestBuilder()..update(updates))._build();

  _$ApplePurchaseRequest._({required this.signedTransaction}) : super._();
  @override
  ApplePurchaseRequest rebuild(void Function(ApplePurchaseRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  ApplePurchaseRequestBuilder toBuilder() => ApplePurchaseRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ApplePurchaseRequest && signedTransaction == other.signedTransaction;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, signedTransaction.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(
      r'ApplePurchaseRequest',
    )..add('signedTransaction', signedTransaction)).toString();
  }
}

class ApplePurchaseRequestBuilder implements Builder<ApplePurchaseRequest, ApplePurchaseRequestBuilder> {
  _$ApplePurchaseRequest? _$v;

  String? _signedTransaction;
  String? get signedTransaction => _$this._signedTransaction;
  set signedTransaction(String? signedTransaction) => _$this._signedTransaction = signedTransaction;

  ApplePurchaseRequestBuilder() {
    ApplePurchaseRequest._defaults(this);
  }

  ApplePurchaseRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _signedTransaction = $v.signedTransaction;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ApplePurchaseRequest other) {
    _$v = other as _$ApplePurchaseRequest;
  }

  @override
  void update(void Function(ApplePurchaseRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ApplePurchaseRequest build() => _build();

  _$ApplePurchaseRequest _build() {
    final _$result =
        _$v ??
        _$ApplePurchaseRequest._(
          signedTransaction: BuiltValueNullFieldError.checkNotNull(
            signedTransaction,
            r'ApplePurchaseRequest',
            'signedTransaction',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
