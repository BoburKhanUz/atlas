// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_link_verify_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$EmailLinkVerifyRequest extends EmailLinkVerifyRequest {
  @override
  final String email;
  @override
  final String code;

  factory _$EmailLinkVerifyRequest([void Function(EmailLinkVerifyRequestBuilder)? updates]) =>
      (EmailLinkVerifyRequestBuilder()..update(updates))._build();

  _$EmailLinkVerifyRequest._({required this.email, required this.code}) : super._();
  @override
  EmailLinkVerifyRequest rebuild(void Function(EmailLinkVerifyRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  EmailLinkVerifyRequestBuilder toBuilder() => EmailLinkVerifyRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is EmailLinkVerifyRequest && email == other.email && code == other.code;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'EmailLinkVerifyRequest')
          ..add('email', email)
          ..add('code', code))
        .toString();
  }
}

class EmailLinkVerifyRequestBuilder implements Builder<EmailLinkVerifyRequest, EmailLinkVerifyRequestBuilder> {
  _$EmailLinkVerifyRequest? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  EmailLinkVerifyRequestBuilder() {
    EmailLinkVerifyRequest._defaults(this);
  }

  EmailLinkVerifyRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _code = $v.code;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(EmailLinkVerifyRequest other) {
    _$v = other as _$EmailLinkVerifyRequest;
  }

  @override
  void update(void Function(EmailLinkVerifyRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  EmailLinkVerifyRequest build() => _build();

  _$EmailLinkVerifyRequest _build() {
    final _$result =
        _$v ??
        _$EmailLinkVerifyRequest._(
          email: BuiltValueNullFieldError.checkNotNull(email, r'EmailLinkVerifyRequest', 'email'),
          code: BuiltValueNullFieldError.checkNotNull(code, r'EmailLinkVerifyRequest', 'code'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
