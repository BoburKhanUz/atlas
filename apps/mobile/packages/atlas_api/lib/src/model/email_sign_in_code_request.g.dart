// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_sign_in_code_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$EmailSignInCodeRequest extends EmailSignInCodeRequest {
  @override
  final String email;

  factory _$EmailSignInCodeRequest([void Function(EmailSignInCodeRequestBuilder)? updates]) =>
      (EmailSignInCodeRequestBuilder()..update(updates))._build();

  _$EmailSignInCodeRequest._({required this.email}) : super._();
  @override
  EmailSignInCodeRequest rebuild(void Function(EmailSignInCodeRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  EmailSignInCodeRequestBuilder toBuilder() => EmailSignInCodeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is EmailSignInCodeRequest && email == other.email;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'EmailSignInCodeRequest')..add('email', email)).toString();
  }
}

class EmailSignInCodeRequestBuilder implements Builder<EmailSignInCodeRequest, EmailSignInCodeRequestBuilder> {
  _$EmailSignInCodeRequest? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  EmailSignInCodeRequestBuilder() {
    EmailSignInCodeRequest._defaults(this);
  }

  EmailSignInCodeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(EmailSignInCodeRequest other) {
    _$v = other as _$EmailSignInCodeRequest;
  }

  @override
  void update(void Function(EmailSignInCodeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  EmailSignInCodeRequest build() => _build();

  _$EmailSignInCodeRequest _build() {
    final _$result =
        _$v ??
        _$EmailSignInCodeRequest._(
          email: BuiltValueNullFieldError.checkNotNull(email, r'EmailSignInCodeRequest', 'email'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
