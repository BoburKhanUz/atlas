// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_list_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PurchaseCheckListResponse extends PurchaseCheckListResponse {
  @override
  final BuiltList<PurchaseCheckSummary> checks;
  @override
  final int? remainingToday;

  factory _$PurchaseCheckListResponse([void Function(PurchaseCheckListResponseBuilder)? updates]) =>
      (PurchaseCheckListResponseBuilder()..update(updates))._build();

  _$PurchaseCheckListResponse._({required this.checks, this.remainingToday}) : super._();
  @override
  PurchaseCheckListResponse rebuild(void Function(PurchaseCheckListResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckListResponseBuilder toBuilder() => PurchaseCheckListResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckListResponse && checks == other.checks && remainingToday == other.remainingToday;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, checks.hashCode);
    _$hash = $jc(_$hash, remainingToday.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckListResponse')
          ..add('checks', checks)
          ..add('remainingToday', remainingToday))
        .toString();
  }
}

class PurchaseCheckListResponseBuilder implements Builder<PurchaseCheckListResponse, PurchaseCheckListResponseBuilder> {
  _$PurchaseCheckListResponse? _$v;

  ListBuilder<PurchaseCheckSummary>? _checks;
  ListBuilder<PurchaseCheckSummary> get checks => _$this._checks ??= ListBuilder<PurchaseCheckSummary>();
  set checks(ListBuilder<PurchaseCheckSummary>? checks) => _$this._checks = checks;

  int? _remainingToday;
  int? get remainingToday => _$this._remainingToday;
  set remainingToday(int? remainingToday) => _$this._remainingToday = remainingToday;

  PurchaseCheckListResponseBuilder() {
    PurchaseCheckListResponse._defaults(this);
  }

  PurchaseCheckListResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _checks = $v.checks.toBuilder();
      _remainingToday = $v.remainingToday;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckListResponse other) {
    _$v = other as _$PurchaseCheckListResponse;
  }

  @override
  void update(void Function(PurchaseCheckListResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckListResponse build() => _build();

  _$PurchaseCheckListResponse _build() {
    _$PurchaseCheckListResponse _$result;
    try {
      _$result = _$v ?? _$PurchaseCheckListResponse._(checks: checks.build(), remainingToday: remainingToday);
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'checks';
        checks.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckListResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
