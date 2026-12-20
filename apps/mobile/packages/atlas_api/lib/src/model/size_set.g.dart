// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_set.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizeSet extends SizeSet {
  @override
  final SizeTops? tops;
  @override
  final SizeBottoms? bottoms;
  @override
  final SizeJeans? jeans;
  @override
  final SizeShoes? shoes;
  @override
  final SizeKids? kids;

  factory _$SizeSet([void Function(SizeSetBuilder)? updates]) => (SizeSetBuilder()..update(updates))._build();

  _$SizeSet._({this.tops, this.bottoms, this.jeans, this.shoes, this.kids}) : super._();
  @override
  SizeSet rebuild(void Function(SizeSetBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizeSetBuilder toBuilder() => SizeSetBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizeSet &&
        tops == other.tops &&
        bottoms == other.bottoms &&
        jeans == other.jeans &&
        shoes == other.shoes &&
        kids == other.kids;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, tops.hashCode);
    _$hash = $jc(_$hash, bottoms.hashCode);
    _$hash = $jc(_$hash, jeans.hashCode);
    _$hash = $jc(_$hash, shoes.hashCode);
    _$hash = $jc(_$hash, kids.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizeSet')
          ..add('tops', tops)
          ..add('bottoms', bottoms)
          ..add('jeans', jeans)
          ..add('shoes', shoes)
          ..add('kids', kids))
        .toString();
  }
}

class SizeSetBuilder implements Builder<SizeSet, SizeSetBuilder> {
  _$SizeSet? _$v;

  SizeTopsBuilder? _tops;
  SizeTopsBuilder get tops => _$this._tops ??= SizeTopsBuilder();
  set tops(SizeTopsBuilder? tops) => _$this._tops = tops;

  SizeBottomsBuilder? _bottoms;
  SizeBottomsBuilder get bottoms => _$this._bottoms ??= SizeBottomsBuilder();
  set bottoms(SizeBottomsBuilder? bottoms) => _$this._bottoms = bottoms;

  SizeJeansBuilder? _jeans;
  SizeJeansBuilder get jeans => _$this._jeans ??= SizeJeansBuilder();
  set jeans(SizeJeansBuilder? jeans) => _$this._jeans = jeans;

  SizeShoesBuilder? _shoes;
  SizeShoesBuilder get shoes => _$this._shoes ??= SizeShoesBuilder();
  set shoes(SizeShoesBuilder? shoes) => _$this._shoes = shoes;

  SizeKidsBuilder? _kids;
  SizeKidsBuilder get kids => _$this._kids ??= SizeKidsBuilder();
  set kids(SizeKidsBuilder? kids) => _$this._kids = kids;

  SizeSetBuilder() {
    SizeSet._defaults(this);
  }

  SizeSetBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _tops = $v.tops?.toBuilder();
      _bottoms = $v.bottoms?.toBuilder();
      _jeans = $v.jeans?.toBuilder();
      _shoes = $v.shoes?.toBuilder();
      _kids = $v.kids?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizeSet other) {
    _$v = other as _$SizeSet;
  }

  @override
  void update(void Function(SizeSetBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizeSet build() => _build();

  _$SizeSet _build() {
    _$SizeSet _$result;
    try {
      _$result =
          _$v ??
          _$SizeSet._(
            tops: _tops?.build(),
            bottoms: _bottoms?.build(),
            jeans: _jeans?.build(),
            shoes: _shoes?.build(),
            kids: _kids?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'tops';
        _tops?.build();
        _$failedField = 'bottoms';
        _bottoms?.build();
        _$failedField = 'jeans';
        _jeans?.build();
        _$failedField = 'shoes';
        _shoes?.build();
        _$failedField = 'kids';
        _kids?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SizeSet', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
