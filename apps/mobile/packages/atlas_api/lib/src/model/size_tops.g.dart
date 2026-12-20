// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_tops.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizeTops extends SizeTops {
  @override
  final String? letter;
  @override
  final int ru;
  @override
  final int eu;
  @override
  final bool between;

  factory _$SizeTops([void Function(SizeTopsBuilder)? updates]) => (SizeTopsBuilder()..update(updates))._build();

  _$SizeTops._({this.letter, required this.ru, required this.eu, required this.between}) : super._();
  @override
  SizeTops rebuild(void Function(SizeTopsBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizeTopsBuilder toBuilder() => SizeTopsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizeTops && letter == other.letter && ru == other.ru && eu == other.eu && between == other.between;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, letter.hashCode);
    _$hash = $jc(_$hash, ru.hashCode);
    _$hash = $jc(_$hash, eu.hashCode);
    _$hash = $jc(_$hash, between.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizeTops')
          ..add('letter', letter)
          ..add('ru', ru)
          ..add('eu', eu)
          ..add('between', between))
        .toString();
  }
}

class SizeTopsBuilder implements Builder<SizeTops, SizeTopsBuilder> {
  _$SizeTops? _$v;

  String? _letter;
  String? get letter => _$this._letter;
  set letter(String? letter) => _$this._letter = letter;

  int? _ru;
  int? get ru => _$this._ru;
  set ru(int? ru) => _$this._ru = ru;

  int? _eu;
  int? get eu => _$this._eu;
  set eu(int? eu) => _$this._eu = eu;

  bool? _between;
  bool? get between => _$this._between;
  set between(bool? between) => _$this._between = between;

  SizeTopsBuilder() {
    SizeTops._defaults(this);
  }

  SizeTopsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _letter = $v.letter;
      _ru = $v.ru;
      _eu = $v.eu;
      _between = $v.between;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizeTops other) {
    _$v = other as _$SizeTops;
  }

  @override
  void update(void Function(SizeTopsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizeTops build() => _build();

  _$SizeTops _build() {
    final _$result =
        _$v ??
        _$SizeTops._(
          letter: letter,
          ru: BuiltValueNullFieldError.checkNotNull(ru, r'SizeTops', 'ru'),
          eu: BuiltValueNullFieldError.checkNotNull(eu, r'SizeTops', 'eu'),
          between: BuiltValueNullFieldError.checkNotNull(between, r'SizeTops', 'between'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
