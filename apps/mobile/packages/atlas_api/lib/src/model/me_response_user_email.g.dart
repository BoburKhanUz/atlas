// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_response_user_email.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MeResponseUserEmail extends MeResponseUserEmail {
  @override
  final AnyOf anyOf;

  factory _$MeResponseUserEmail([void Function(MeResponseUserEmailBuilder)? updates]) =>
      (MeResponseUserEmailBuilder()..update(updates))._build();

  _$MeResponseUserEmail._({required this.anyOf}) : super._();
  @override
  MeResponseUserEmail rebuild(void Function(MeResponseUserEmailBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  MeResponseUserEmailBuilder toBuilder() => MeResponseUserEmailBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MeResponseUserEmail && anyOf == other.anyOf;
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
    return (newBuiltValueToStringHelper(r'MeResponseUserEmail')..add('anyOf', anyOf)).toString();
  }
}

class MeResponseUserEmailBuilder implements Builder<MeResponseUserEmail, MeResponseUserEmailBuilder> {
  _$MeResponseUserEmail? _$v;

  AnyOf? _anyOf;
  AnyOf? get anyOf => _$this._anyOf;
  set anyOf(AnyOf? anyOf) => _$this._anyOf = anyOf;

  MeResponseUserEmailBuilder() {
    MeResponseUserEmail._defaults(this);
  }

  MeResponseUserEmailBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _anyOf = $v.anyOf;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MeResponseUserEmail other) {
    _$v = other as _$MeResponseUserEmail;
  }

  @override
  void update(void Function(MeResponseUserEmailBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MeResponseUserEmail build() => _build();

  _$MeResponseUserEmail _build() {
    final _$result =
        _$v ??
        _$MeResponseUserEmail._(anyOf: BuiltValueNullFieldError.checkNotNull(anyOf, r'MeResponseUserEmail', 'anyOf'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
