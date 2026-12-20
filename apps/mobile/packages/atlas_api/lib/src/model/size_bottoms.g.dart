// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_bottoms.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizeBottoms extends SizeBottoms {
  @override
  final int ru;
  @override
  final bool between;

  factory _$SizeBottoms([void Function(SizeBottomsBuilder)? updates]) =>
      (SizeBottomsBuilder()..update(updates))._build();

  _$SizeBottoms._({required this.ru, required this.between}) : super._();
  @override
  SizeBottoms rebuild(void Function(SizeBottomsBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizeBottomsBuilder toBuilder() => SizeBottomsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizeBottoms && ru == other.ru && between == other.between;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, ru.hashCode);
    _$hash = $jc(_$hash, between.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizeBottoms')
          ..add('ru', ru)
          ..add('between', between))
        .toString();
  }
}

class SizeBottomsBuilder implements Builder<SizeBottoms, SizeBottomsBuilder> {
  _$SizeBottoms? _$v;

  int? _ru;
  int? get ru => _$this._ru;
  set ru(int? ru) => _$this._ru = ru;

  bool? _between;
  bool? get between => _$this._between;
  set between(bool? between) => _$this._between = between;

  SizeBottomsBuilder() {
    SizeBottoms._defaults(this);
  }

  SizeBottomsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _ru = $v.ru;
      _between = $v.between;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizeBottoms other) {
    _$v = other as _$SizeBottoms;
  }

  @override
  void update(void Function(SizeBottomsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizeBottoms build() => _build();

  _$SizeBottoms _build() {
    final _$result =
        _$v ??
        _$SizeBottoms._(
          ru: BuiltValueNullFieldError.checkNotNull(ru, r'SizeBottoms', 'ru'),
          between: BuiltValueNullFieldError.checkNotNull(between, r'SizeBottoms', 'between'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
