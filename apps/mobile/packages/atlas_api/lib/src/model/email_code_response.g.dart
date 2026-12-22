// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_code_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$EmailCodeResponse extends EmailCodeResponse {
  @override
  final String email;
  @override
  final int expiresInSeconds;
  @override
  final int resendAfterSeconds;

  factory _$EmailCodeResponse([void Function(EmailCodeResponseBuilder)? updates]) =>
      (EmailCodeResponseBuilder()..update(updates))._build();

  _$EmailCodeResponse._({required this.email, required this.expiresInSeconds, required this.resendAfterSeconds})
    : super._();
  @override
  EmailCodeResponse rebuild(void Function(EmailCodeResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  EmailCodeResponseBuilder toBuilder() => EmailCodeResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is EmailCodeResponse &&
        email == other.email &&
        expiresInSeconds == other.expiresInSeconds &&
        resendAfterSeconds == other.resendAfterSeconds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, expiresInSeconds.hashCode);
    _$hash = $jc(_$hash, resendAfterSeconds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'EmailCodeResponse')
          ..add('email', email)
          ..add('expiresInSeconds', expiresInSeconds)
          ..add('resendAfterSeconds', resendAfterSeconds))
        .toString();
  }
}

class EmailCodeResponseBuilder implements Builder<EmailCodeResponse, EmailCodeResponseBuilder> {
  _$EmailCodeResponse? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  int? _expiresInSeconds;
  int? get expiresInSeconds => _$this._expiresInSeconds;
  set expiresInSeconds(int? expiresInSeconds) => _$this._expiresInSeconds = expiresInSeconds;

  int? _resendAfterSeconds;
  int? get resendAfterSeconds => _$this._resendAfterSeconds;
  set resendAfterSeconds(int? resendAfterSeconds) => _$this._resendAfterSeconds = resendAfterSeconds;

  EmailCodeResponseBuilder() {
    EmailCodeResponse._defaults(this);
  }

  EmailCodeResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _expiresInSeconds = $v.expiresInSeconds;
      _resendAfterSeconds = $v.resendAfterSeconds;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(EmailCodeResponse other) {
    _$v = other as _$EmailCodeResponse;
  }

  @override
  void update(void Function(EmailCodeResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  EmailCodeResponse build() => _build();

  _$EmailCodeResponse _build() {
    final _$result =
        _$v ??
        _$EmailCodeResponse._(
          email: BuiltValueNullFieldError.checkNotNull(email, r'EmailCodeResponse', 'email'),
          expiresInSeconds: BuiltValueNullFieldError.checkNotNull(
            expiresInSeconds,
            r'EmailCodeResponse',
            'expiresInSeconds',
          ),
          resendAfterSeconds: BuiltValueNullFieldError.checkNotNull(
            resendAfterSeconds,
            r'EmailCodeResponse',
            'resendAfterSeconds',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
