// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payment_order_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PaymentOrderResponse extends PaymentOrderResponse {
  @override
  final PaymentOrder order;

  factory _$PaymentOrderResponse([void Function(PaymentOrderResponseBuilder)? updates]) =>
      (PaymentOrderResponseBuilder()..update(updates))._build();

  _$PaymentOrderResponse._({required this.order}) : super._();
  @override
  PaymentOrderResponse rebuild(void Function(PaymentOrderResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PaymentOrderResponseBuilder toBuilder() => PaymentOrderResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaymentOrderResponse && order == other.order;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, order.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaymentOrderResponse')..add('order', order)).toString();
  }
}

class PaymentOrderResponseBuilder implements Builder<PaymentOrderResponse, PaymentOrderResponseBuilder> {
  _$PaymentOrderResponse? _$v;

  PaymentOrderBuilder? _order;
  PaymentOrderBuilder get order => _$this._order ??= PaymentOrderBuilder();
  set order(PaymentOrderBuilder? order) => _$this._order = order;

  PaymentOrderResponseBuilder() {
    PaymentOrderResponse._defaults(this);
  }

  PaymentOrderResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _order = $v.order.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaymentOrderResponse other) {
    _$v = other as _$PaymentOrderResponse;
  }

  @override
  void update(void Function(PaymentOrderResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PaymentOrderResponse build() => _build();

  _$PaymentOrderResponse _build() {
    _$PaymentOrderResponse _$result;
    try {
      _$result = _$v ?? _$PaymentOrderResponse._(order: order.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'order';
        order.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PaymentOrderResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
