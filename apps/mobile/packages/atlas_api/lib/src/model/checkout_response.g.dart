// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'checkout_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CheckoutResponse extends CheckoutResponse {
  @override
  final PaymentOrder order;
  @override
  final String paymentUrl;

  factory _$CheckoutResponse([void Function(CheckoutResponseBuilder)? updates]) =>
      (CheckoutResponseBuilder()..update(updates))._build();

  _$CheckoutResponse._({required this.order, required this.paymentUrl}) : super._();
  @override
  CheckoutResponse rebuild(void Function(CheckoutResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  CheckoutResponseBuilder toBuilder() => CheckoutResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CheckoutResponse && order == other.order && paymentUrl == other.paymentUrl;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, order.hashCode);
    _$hash = $jc(_$hash, paymentUrl.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CheckoutResponse')
          ..add('order', order)
          ..add('paymentUrl', paymentUrl))
        .toString();
  }
}

class CheckoutResponseBuilder implements Builder<CheckoutResponse, CheckoutResponseBuilder> {
  _$CheckoutResponse? _$v;

  PaymentOrderBuilder? _order;
  PaymentOrderBuilder get order => _$this._order ??= PaymentOrderBuilder();
  set order(PaymentOrderBuilder? order) => _$this._order = order;

  String? _paymentUrl;
  String? get paymentUrl => _$this._paymentUrl;
  set paymentUrl(String? paymentUrl) => _$this._paymentUrl = paymentUrl;

  CheckoutResponseBuilder() {
    CheckoutResponse._defaults(this);
  }

  CheckoutResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _order = $v.order.toBuilder();
      _paymentUrl = $v.paymentUrl;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CheckoutResponse other) {
    _$v = other as _$CheckoutResponse;
  }

  @override
  void update(void Function(CheckoutResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CheckoutResponse build() => _build();

  _$CheckoutResponse _build() {
    _$CheckoutResponse _$result;
    try {
      _$result =
          _$v ??
          _$CheckoutResponse._(
            order: order.build(),
            paymentUrl: BuiltValueNullFieldError.checkNotNull(paymentUrl, r'CheckoutResponse', 'paymentUrl'),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'order';
        order.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'CheckoutResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
