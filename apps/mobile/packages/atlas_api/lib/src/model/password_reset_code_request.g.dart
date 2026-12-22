// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'password_reset_code_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PasswordResetCodeRequest extends PasswordResetCodeRequest {
  @override
  final String email;
  @override
  final String code;
  @override
  final String password;

  factory _$PasswordResetCodeRequest([void Function(PasswordResetCodeRequestBuilder)? updates]) =>
      (PasswordResetCodeRequestBuilder()..update(updates))._build();

  _$PasswordResetCodeRequest._({required this.email, required this.code, required this.password}) : super._();
  @override
  PasswordResetCodeRequest rebuild(void Function(PasswordResetCodeRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PasswordResetCodeRequestBuilder toBuilder() => PasswordResetCodeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PasswordResetCodeRequest &&
        email == other.email &&
        code == other.code &&
        password == other.password;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, password.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PasswordResetCodeRequest')
          ..add('email', email)
          ..add('code', code)
          ..add('password', password))
        .toString();
  }
}

class PasswordResetCodeRequestBuilder implements Builder<PasswordResetCodeRequest, PasswordResetCodeRequestBuilder> {
  _$PasswordResetCodeRequest? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  String? _password;
  String? get password => _$this._password;
  set password(String? password) => _$this._password = password;

  PasswordResetCodeRequestBuilder() {
    PasswordResetCodeRequest._defaults(this);
  }

  PasswordResetCodeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _code = $v.code;
      _password = $v.password;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PasswordResetCodeRequest other) {
    _$v = other as _$PasswordResetCodeRequest;
  }

  @override
  void update(void Function(PasswordResetCodeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PasswordResetCodeRequest build() => _build();

  _$PasswordResetCodeRequest _build() {
    final _$result =
        _$v ??
        _$PasswordResetCodeRequest._(
          email: BuiltValueNullFieldError.checkNotNull(email, r'PasswordResetCodeRequest', 'email'),
          code: BuiltValueNullFieldError.checkNotNull(code, r'PasswordResetCodeRequest', 'code'),
          password: BuiltValueNullFieldError.checkNotNull(password, r'PasswordResetCodeRequest', 'password'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
