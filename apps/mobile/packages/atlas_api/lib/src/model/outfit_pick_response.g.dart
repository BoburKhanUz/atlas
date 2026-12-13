// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'outfit_pick_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$OutfitPickResponse extends OutfitPickResponse {
  @override
  final OutfitPick pick;

  factory _$OutfitPickResponse([void Function(OutfitPickResponseBuilder)? updates]) =>
      (OutfitPickResponseBuilder()..update(updates))._build();

  _$OutfitPickResponse._({required this.pick}) : super._();
  @override
  OutfitPickResponse rebuild(void Function(OutfitPickResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  OutfitPickResponseBuilder toBuilder() => OutfitPickResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is OutfitPickResponse && pick == other.pick;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, pick.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'OutfitPickResponse')..add('pick', pick)).toString();
  }
}

class OutfitPickResponseBuilder implements Builder<OutfitPickResponse, OutfitPickResponseBuilder> {
  _$OutfitPickResponse? _$v;

  OutfitPickBuilder? _pick;
  OutfitPickBuilder get pick => _$this._pick ??= OutfitPickBuilder();
  set pick(OutfitPickBuilder? pick) => _$this._pick = pick;

  OutfitPickResponseBuilder() {
    OutfitPickResponse._defaults(this);
  }

  OutfitPickResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _pick = $v.pick.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(OutfitPickResponse other) {
    _$v = other as _$OutfitPickResponse;
  }

  @override
  void update(void Function(OutfitPickResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  OutfitPickResponse build() => _build();

  _$OutfitPickResponse _build() {
    _$OutfitPickResponse _$result;
    try {
      _$result = _$v ?? _$OutfitPickResponse._(pick: pick.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'pick';
        pick.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'OutfitPickResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
