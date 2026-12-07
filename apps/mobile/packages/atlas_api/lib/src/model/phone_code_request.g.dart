// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'phone_code_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PhoneCodeRequest extends PhoneCodeRequest {
  @override
  final String phone;

  factory _$PhoneCodeRequest([void Function(PhoneCodeRequestBuilder)? updates]) =>
      (PhoneCodeRequestBuilder()..update(updates))._build();

  _$PhoneCodeRequest._({required this.phone}) : super._();
  @override
  PhoneCodeRequest rebuild(void Function(PhoneCodeRequestBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PhoneCodeRequestBuilder toBuilder() => PhoneCodeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PhoneCodeRequest && phone == other.phone;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PhoneCodeRequest')..add('phone', phone)).toString();
  }
}

class PhoneCodeRequestBuilder implements Builder<PhoneCodeRequest, PhoneCodeRequestBuilder> {
  _$PhoneCodeRequest? _$v;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  PhoneCodeRequestBuilder() {
    PhoneCodeRequest._defaults(this);
  }

  PhoneCodeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _phone = $v.phone;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PhoneCodeRequest other) {
    _$v = other as _$PhoneCodeRequest;
  }

  @override
  void update(void Function(PhoneCodeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PhoneCodeRequest build() => _build();

  _$PhoneCodeRequest _build() {
    final _$result =
        _$v ?? _$PhoneCodeRequest._(phone: BuiltValueNullFieldError.checkNotNull(phone, r'PhoneCodeRequest', 'phone'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
