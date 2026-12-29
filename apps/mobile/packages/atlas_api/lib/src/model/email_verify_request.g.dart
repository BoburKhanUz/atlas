// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_verify_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$EmailVerifyRequest extends EmailVerifyRequest {
  @override
  final String email;
  @override
  final String code;
  @override
  final String? deviceName;
  @override
  final Language? language;

  factory _$EmailVerifyRequest([void Function(EmailVerifyRequestBuilder)? updates]) =>
      (EmailVerifyRequestBuilder()..update(updates))._build();

  _$EmailVerifyRequest._({required this.email, required this.code, this.deviceName, this.language}) : super._();
  @override
  EmailVerifyRequest rebuild(void Function(EmailVerifyRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  EmailVerifyRequestBuilder toBuilder() => EmailVerifyRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is EmailVerifyRequest &&
        email == other.email &&
        code == other.code &&
        deviceName == other.deviceName &&
        language == other.language;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, deviceName.hashCode);
    _$hash = $jc(_$hash, language.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'EmailVerifyRequest')
          ..add('email', email)
          ..add('code', code)
          ..add('deviceName', deviceName)
          ..add('language', language))
        .toString();
  }
}

class EmailVerifyRequestBuilder implements Builder<EmailVerifyRequest, EmailVerifyRequestBuilder> {
  _$EmailVerifyRequest? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  String? _deviceName;
  String? get deviceName => _$this._deviceName;
  set deviceName(String? deviceName) => _$this._deviceName = deviceName;

  Language? _language;
  Language? get language => _$this._language;
  set language(Language? language) => _$this._language = language;

  EmailVerifyRequestBuilder() {
    EmailVerifyRequest._defaults(this);
  }

  EmailVerifyRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _code = $v.code;
      _deviceName = $v.deviceName;
      _language = $v.language;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(EmailVerifyRequest other) {
    _$v = other as _$EmailVerifyRequest;
  }

  @override
  void update(void Function(EmailVerifyRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  EmailVerifyRequest build() => _build();

  _$EmailVerifyRequest _build() {
    final _$result =
        _$v ??
        _$EmailVerifyRequest._(
          email: BuiltValueNullFieldError.checkNotNull(email, r'EmailVerifyRequest', 'email'),
          code: BuiltValueNullFieldError.checkNotNull(code, r'EmailVerifyRequest', 'code'),
          deviceName: deviceName,
          language: language,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
