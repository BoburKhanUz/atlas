// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PurchaseCheckResponse extends PurchaseCheckResponse {
  @override
  final PurchaseCheck check;

  factory _$PurchaseCheckResponse([void Function(PurchaseCheckResponseBuilder)? updates]) =>
      (PurchaseCheckResponseBuilder()..update(updates))._build();

  _$PurchaseCheckResponse._({required this.check}) : super._();
  @override
  PurchaseCheckResponse rebuild(void Function(PurchaseCheckResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckResponseBuilder toBuilder() => PurchaseCheckResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckResponse && check == other.check;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, check.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckResponse')..add('check', check)).toString();
  }
}

class PurchaseCheckResponseBuilder implements Builder<PurchaseCheckResponse, PurchaseCheckResponseBuilder> {
  _$PurchaseCheckResponse? _$v;

  PurchaseCheckBuilder? _check;
  PurchaseCheckBuilder get check => _$this._check ??= PurchaseCheckBuilder();
  set check(PurchaseCheckBuilder? check) => _$this._check = check;

  PurchaseCheckResponseBuilder() {
    PurchaseCheckResponse._defaults(this);
  }

  PurchaseCheckResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _check = $v.check.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckResponse other) {
    _$v = other as _$PurchaseCheckResponse;
  }

  @override
  void update(void Function(PurchaseCheckResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckResponse build() => _build();

  _$PurchaseCheckResponse _build() {
    _$PurchaseCheckResponse _$result;
    try {
      _$result = _$v ?? _$PurchaseCheckResponse._(check: check.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'check';
        check.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
