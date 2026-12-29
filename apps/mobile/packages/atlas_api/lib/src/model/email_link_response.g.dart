// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_link_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$EmailLinkResponse extends EmailLinkResponse {
  @override
  final String email;

  factory _$EmailLinkResponse([void Function(EmailLinkResponseBuilder)? updates]) =>
      (EmailLinkResponseBuilder()..update(updates))._build();

  _$EmailLinkResponse._({required this.email}) : super._();
  @override
  EmailLinkResponse rebuild(void Function(EmailLinkResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  EmailLinkResponseBuilder toBuilder() => EmailLinkResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is EmailLinkResponse && email == other.email;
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
    return (newBuiltValueToStringHelper(r'EmailLinkResponse')..add('email', email)).toString();
  }
}

class EmailLinkResponseBuilder implements Builder<EmailLinkResponse, EmailLinkResponseBuilder> {
  _$EmailLinkResponse? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  EmailLinkResponseBuilder() {
    EmailLinkResponse._defaults(this);
  }

  EmailLinkResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(EmailLinkResponse other) {
    _$v = other as _$EmailLinkResponse;
  }

  @override
  void update(void Function(EmailLinkResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  EmailLinkResponse build() => _build();

  _$EmailLinkResponse _build() {
    final _$result =
        _$v ??
        _$EmailLinkResponse._(email: BuiltValueNullFieldError.checkNotNull(email, r'EmailLinkResponse', 'email'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
