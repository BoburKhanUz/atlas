// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_kids.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizeKids extends SizeKids {
  @override
  final int height;
  @override
  final bool between;

  factory _$SizeKids([void Function(SizeKidsBuilder)? updates]) => (SizeKidsBuilder()..update(updates))._build();

  _$SizeKids._({required this.height, required this.between}) : super._();
  @override
  SizeKids rebuild(void Function(SizeKidsBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizeKidsBuilder toBuilder() => SizeKidsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizeKids && height == other.height && between == other.between;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, height.hashCode);
    _$hash = $jc(_$hash, between.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizeKids')
          ..add('height', height)
          ..add('between', between))
        .toString();
  }
}

class SizeKidsBuilder implements Builder<SizeKids, SizeKidsBuilder> {
  _$SizeKids? _$v;

  int? _height;
  int? get height => _$this._height;
  set height(int? height) => _$this._height = height;

  bool? _between;
  bool? get between => _$this._between;
  set between(bool? between) => _$this._between = between;

  SizeKidsBuilder() {
    SizeKids._defaults(this);
  }

  SizeKidsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _height = $v.height;
      _between = $v.between;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizeKids other) {
    _$v = other as _$SizeKids;
  }

  @override
  void update(void Function(SizeKidsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizeKids build() => _build();

  _$SizeKids _build() {
    final _$result =
        _$v ??
        _$SizeKids._(
          height: BuiltValueNullFieldError.checkNotNull(height, r'SizeKids', 'height'),
          between: BuiltValueNullFieldError.checkNotNull(between, r'SizeKids', 'between'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
