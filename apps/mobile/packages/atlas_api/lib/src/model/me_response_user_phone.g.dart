// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_response_user_phone.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MeResponseUserPhone extends MeResponseUserPhone {
  @override
  final AnyOf anyOf;

  factory _$MeResponseUserPhone([void Function(MeResponseUserPhoneBuilder)? updates]) =>
      (MeResponseUserPhoneBuilder()..update(updates))._build();

  _$MeResponseUserPhone._({required this.anyOf}) : super._();
  @override
  MeResponseUserPhone rebuild(void Function(MeResponseUserPhoneBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  MeResponseUserPhoneBuilder toBuilder() => MeResponseUserPhoneBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MeResponseUserPhone && anyOf == other.anyOf;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, anyOf.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MeResponseUserPhone')..add('anyOf', anyOf)).toString();
  }
}

class MeResponseUserPhoneBuilder implements Builder<MeResponseUserPhone, MeResponseUserPhoneBuilder> {
  _$MeResponseUserPhone? _$v;

  AnyOf? _anyOf;
  AnyOf? get anyOf => _$this._anyOf;
  set anyOf(AnyOf? anyOf) => _$this._anyOf = anyOf;

  MeResponseUserPhoneBuilder() {
    MeResponseUserPhone._defaults(this);
  }

  MeResponseUserPhoneBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _anyOf = $v.anyOf;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MeResponseUserPhone other) {
    _$v = other as _$MeResponseUserPhone;
  }

  @override
  void update(void Function(MeResponseUserPhoneBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MeResponseUserPhone build() => _build();

  _$MeResponseUserPhone _build() {
    final _$result =
        _$v ??
        _$MeResponseUserPhone._(anyOf: BuiltValueNullFieldError.checkNotNull(anyOf, r'MeResponseUserPhone', 'anyOf'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
