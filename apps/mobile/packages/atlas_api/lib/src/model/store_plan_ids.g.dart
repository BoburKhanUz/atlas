// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'store_plan_ids.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$StorePlanIds extends StorePlanIds {
  @override
  final String monthly;
  @override
  final String yearly;

  factory _$StorePlanIds([void Function(StorePlanIdsBuilder)? updates]) =>
      (StorePlanIdsBuilder()..update(updates))._build();

  _$StorePlanIds._({required this.monthly, required this.yearly}) : super._();
  @override
  StorePlanIds rebuild(void Function(StorePlanIdsBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  StorePlanIdsBuilder toBuilder() => StorePlanIdsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StorePlanIds && monthly == other.monthly && yearly == other.yearly;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, monthly.hashCode);
    _$hash = $jc(_$hash, yearly.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StorePlanIds')
          ..add('monthly', monthly)
          ..add('yearly', yearly))
        .toString();
  }
}

class StorePlanIdsBuilder implements Builder<StorePlanIds, StorePlanIdsBuilder> {
  _$StorePlanIds? _$v;

  String? _monthly;
  String? get monthly => _$this._monthly;
  set monthly(String? monthly) => _$this._monthly = monthly;

  String? _yearly;
  String? get yearly => _$this._yearly;
  set yearly(String? yearly) => _$this._yearly = yearly;

  StorePlanIdsBuilder() {
    StorePlanIds._defaults(this);
  }

  StorePlanIdsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _monthly = $v.monthly;
      _yearly = $v.yearly;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StorePlanIds other) {
    _$v = other as _$StorePlanIds;
  }

  @override
  void update(void Function(StorePlanIdsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StorePlanIds build() => _build();

  _$StorePlanIds _build() {
    final _$result =
        _$v ??
        _$StorePlanIds._(
          monthly: BuiltValueNullFieldError.checkNotNull(monthly, r'StorePlanIds', 'monthly'),
          yearly: BuiltValueNullFieldError.checkNotNull(yearly, r'StorePlanIds', 'yearly'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
