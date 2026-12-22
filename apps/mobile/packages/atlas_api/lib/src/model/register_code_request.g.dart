// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'register_code_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$RegisterCodeRequest extends RegisterCodeRequest {
  @override
  final String email;

  factory _$RegisterCodeRequest([void Function(RegisterCodeRequestBuilder)? updates]) =>
      (RegisterCodeRequestBuilder()..update(updates))._build();

  _$RegisterCodeRequest._({required this.email}) : super._();
  @override
  RegisterCodeRequest rebuild(void Function(RegisterCodeRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  RegisterCodeRequestBuilder toBuilder() => RegisterCodeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RegisterCodeRequest && email == other.email;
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
    return (newBuiltValueToStringHelper(r'RegisterCodeRequest')..add('email', email)).toString();
  }
}

class RegisterCodeRequestBuilder implements Builder<RegisterCodeRequest, RegisterCodeRequestBuilder> {
  _$RegisterCodeRequest? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  RegisterCodeRequestBuilder() {
    RegisterCodeRequest._defaults(this);
  }

  RegisterCodeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RegisterCodeRequest other) {
    _$v = other as _$RegisterCodeRequest;
  }

  @override
  void update(void Function(RegisterCodeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RegisterCodeRequest build() => _build();

  _$RegisterCodeRequest _build() {
    final _$result =
        _$v ??
        _$RegisterCodeRequest._(email: BuiltValueNullFieldError.checkNotNull(email, r'RegisterCodeRequest', 'email'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
