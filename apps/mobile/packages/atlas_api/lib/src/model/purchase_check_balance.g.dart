// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_balance.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PurchaseCheckBalance extends PurchaseCheckBalance {
  @override
  final int before;
  @override
  final int after;

  factory _$PurchaseCheckBalance([void Function(PurchaseCheckBalanceBuilder)? updates]) =>
      (PurchaseCheckBalanceBuilder()..update(updates))._build();

  _$PurchaseCheckBalance._({required this.before, required this.after}) : super._();
  @override
  PurchaseCheckBalance rebuild(void Function(PurchaseCheckBalanceBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckBalanceBuilder toBuilder() => PurchaseCheckBalanceBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckBalance && before == other.before && after == other.after;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, before.hashCode);
    _$hash = $jc(_$hash, after.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckBalance')
          ..add('before', before)
          ..add('after', after))
        .toString();
  }
}

class PurchaseCheckBalanceBuilder implements Builder<PurchaseCheckBalance, PurchaseCheckBalanceBuilder> {
  _$PurchaseCheckBalance? _$v;

  int? _before;
  int? get before => _$this._before;
  set before(int? before) => _$this._before = before;

  int? _after;
  int? get after => _$this._after;
  set after(int? after) => _$this._after = after;

  PurchaseCheckBalanceBuilder() {
    PurchaseCheckBalance._defaults(this);
  }

  PurchaseCheckBalanceBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _before = $v.before;
      _after = $v.after;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckBalance other) {
    _$v = other as _$PurchaseCheckBalance;
  }

  @override
  void update(void Function(PurchaseCheckBalanceBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckBalance build() => _build();

  _$PurchaseCheckBalance _build() {
    final _$result =
        _$v ??
        _$PurchaseCheckBalance._(
          before: BuiltValueNullFieldError.checkNotNull(before, r'PurchaseCheckBalance', 'before'),
          after: BuiltValueNullFieldError.checkNotNull(after, r'PurchaseCheckBalance', 'after'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
