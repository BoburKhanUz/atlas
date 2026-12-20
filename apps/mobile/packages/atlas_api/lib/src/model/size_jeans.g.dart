// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_jeans.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizeJeans extends SizeJeans {
  @override
  final int w;
  @override
  final int? l;

  factory _$SizeJeans([void Function(SizeJeansBuilder)? updates]) => (SizeJeansBuilder()..update(updates))._build();

  _$SizeJeans._({required this.w, this.l}) : super._();
  @override
  SizeJeans rebuild(void Function(SizeJeansBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizeJeansBuilder toBuilder() => SizeJeansBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizeJeans && w == other.w && l == other.l;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, w.hashCode);
    _$hash = $jc(_$hash, l.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizeJeans')
          ..add('w', w)
          ..add('l', l))
        .toString();
  }
}

class SizeJeansBuilder implements Builder<SizeJeans, SizeJeansBuilder> {
  _$SizeJeans? _$v;

  int? _w;
  int? get w => _$this._w;
  set w(int? w) => _$this._w = w;

  int? _l;
  int? get l => _$this._l;
  set l(int? l) => _$this._l = l;

  SizeJeansBuilder() {
    SizeJeans._defaults(this);
  }

  SizeJeansBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _w = $v.w;
      _l = $v.l;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizeJeans other) {
    _$v = other as _$SizeJeans;
  }

  @override
  void update(void Function(SizeJeansBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizeJeans build() => _build();

  _$SizeJeans _build() {
    final _$result = _$v ?? _$SizeJeans._(w: BuiltValueNullFieldError.checkNotNull(w, r'SizeJeans', 'w'), l: l);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
