// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stylist_outfit.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$StylistOutfit extends StylistOutfit {
  @override
  final bool canSave;
  @override
  final String? savedOutfitId;

  factory _$StylistOutfit([void Function(StylistOutfitBuilder)? updates]) =>
      (StylistOutfitBuilder()..update(updates))._build();

  _$StylistOutfit._({required this.canSave, this.savedOutfitId}) : super._();
  @override
  StylistOutfit rebuild(void Function(StylistOutfitBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  StylistOutfitBuilder toBuilder() => StylistOutfitBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StylistOutfit && canSave == other.canSave && savedOutfitId == other.savedOutfitId;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, canSave.hashCode);
    _$hash = $jc(_$hash, savedOutfitId.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StylistOutfit')
          ..add('canSave', canSave)
          ..add('savedOutfitId', savedOutfitId))
        .toString();
  }
}

class StylistOutfitBuilder implements Builder<StylistOutfit, StylistOutfitBuilder> {
  _$StylistOutfit? _$v;

  bool? _canSave;
  bool? get canSave => _$this._canSave;
  set canSave(bool? canSave) => _$this._canSave = canSave;

  String? _savedOutfitId;
  String? get savedOutfitId => _$this._savedOutfitId;
  set savedOutfitId(String? savedOutfitId) => _$this._savedOutfitId = savedOutfitId;

  StylistOutfitBuilder() {
    StylistOutfit._defaults(this);
  }

  StylistOutfitBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _canSave = $v.canSave;
      _savedOutfitId = $v.savedOutfitId;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StylistOutfit other) {
    _$v = other as _$StylistOutfit;
  }

  @override
  void update(void Function(StylistOutfitBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StylistOutfit build() => _build();

  _$StylistOutfit _build() {
    final _$result =
        _$v ??
        _$StylistOutfit._(
          canSave: BuiltValueNullFieldError.checkNotNull(canSave, r'StylistOutfit', 'canSave'),
          savedOutfitId: savedOutfitId,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
