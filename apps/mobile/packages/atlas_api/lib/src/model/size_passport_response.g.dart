// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_passport_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizePassportResponse extends SizePassportResponse {
  @override
  final SizePassport? passport;

  factory _$SizePassportResponse([void Function(SizePassportResponseBuilder)? updates]) =>
      (SizePassportResponseBuilder()..update(updates))._build();

  _$SizePassportResponse._({this.passport}) : super._();
  @override
  SizePassportResponse rebuild(void Function(SizePassportResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  SizePassportResponseBuilder toBuilder() => SizePassportResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePassportResponse && passport == other.passport;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, passport.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePassportResponse')..add('passport', passport)).toString();
  }
}

class SizePassportResponseBuilder implements Builder<SizePassportResponse, SizePassportResponseBuilder> {
  _$SizePassportResponse? _$v;

  SizePassportBuilder? _passport;
  SizePassportBuilder get passport => _$this._passport ??= SizePassportBuilder();
  set passport(SizePassportBuilder? passport) => _$this._passport = passport;

  SizePassportResponseBuilder() {
    SizePassportResponse._defaults(this);
  }

  SizePassportResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _passport = $v.passport?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePassportResponse other) {
    _$v = other as _$SizePassportResponse;
  }

  @override
  void update(void Function(SizePassportResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePassportResponse build() => _build();

  _$SizePassportResponse _build() {
    _$SizePassportResponse _$result;
    try {
      _$result = _$v ?? _$SizePassportResponse._(passport: _passport?.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'passport';
        _passport?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SizePassportResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
