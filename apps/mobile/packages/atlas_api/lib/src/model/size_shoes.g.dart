// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_shoes.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizeShoes extends SizeShoes {
  @override
  final num eu;
  @override
  final num footCm;
  @override
  final bool between;

  factory _$SizeShoes([void Function(SizeShoesBuilder)? updates]) => (SizeShoesBuilder()..update(updates))._build();

  _$SizeShoes._({required this.eu, required this.footCm, required this.between}) : super._();
  @override
  SizeShoes rebuild(void Function(SizeShoesBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizeShoesBuilder toBuilder() => SizeShoesBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizeShoes && eu == other.eu && footCm == other.footCm && between == other.between;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, eu.hashCode);
    _$hash = $jc(_$hash, footCm.hashCode);
    _$hash = $jc(_$hash, between.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizeShoes')
          ..add('eu', eu)
          ..add('footCm', footCm)
          ..add('between', between))
        .toString();
  }
}

class SizeShoesBuilder implements Builder<SizeShoes, SizeShoesBuilder> {
  _$SizeShoes? _$v;

  num? _eu;
  num? get eu => _$this._eu;
  set eu(num? eu) => _$this._eu = eu;

  num? _footCm;
  num? get footCm => _$this._footCm;
  set footCm(num? footCm) => _$this._footCm = footCm;

  bool? _between;
  bool? get between => _$this._between;
  set between(bool? between) => _$this._between = between;

  SizeShoesBuilder() {
    SizeShoes._defaults(this);
  }

  SizeShoesBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _eu = $v.eu;
      _footCm = $v.footCm;
      _between = $v.between;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizeShoes other) {
    _$v = other as _$SizeShoes;
  }

  @override
  void update(void Function(SizeShoesBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizeShoes build() => _build();

  _$SizeShoes _build() {
    final _$result =
        _$v ??
        _$SizeShoes._(
          eu: BuiltValueNullFieldError.checkNotNull(eu, r'SizeShoes', 'eu'),
          footCm: BuiltValueNullFieldError.checkNotNull(footCm, r'SizeShoes', 'footCm'),
          between: BuiltValueNullFieldError.checkNotNull(between, r'SizeShoes', 'between'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
