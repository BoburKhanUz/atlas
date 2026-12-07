// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'phone_link_verify_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PhoneLinkVerifyRequest extends PhoneLinkVerifyRequest {
  @override
  final String phone;
  @override
  final String code;

  factory _$PhoneLinkVerifyRequest([void Function(PhoneLinkVerifyRequestBuilder)? updates]) =>
      (PhoneLinkVerifyRequestBuilder()..update(updates))._build();

  _$PhoneLinkVerifyRequest._({required this.phone, required this.code}) : super._();
  @override
  PhoneLinkVerifyRequest rebuild(void Function(PhoneLinkVerifyRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PhoneLinkVerifyRequestBuilder toBuilder() => PhoneLinkVerifyRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PhoneLinkVerifyRequest && phone == other.phone && code == other.code;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PhoneLinkVerifyRequest')
          ..add('phone', phone)
          ..add('code', code))
        .toString();
  }
}

class PhoneLinkVerifyRequestBuilder implements Builder<PhoneLinkVerifyRequest, PhoneLinkVerifyRequestBuilder> {
  _$PhoneLinkVerifyRequest? _$v;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  PhoneLinkVerifyRequestBuilder() {
    PhoneLinkVerifyRequest._defaults(this);
  }

  PhoneLinkVerifyRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _phone = $v.phone;
      _code = $v.code;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PhoneLinkVerifyRequest other) {
    _$v = other as _$PhoneLinkVerifyRequest;
  }

  @override
  void update(void Function(PhoneLinkVerifyRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PhoneLinkVerifyRequest build() => _build();

  _$PhoneLinkVerifyRequest _build() {
    final _$result =
        _$v ??
        _$PhoneLinkVerifyRequest._(
          phone: BuiltValueNullFieldError.checkNotNull(phone, r'PhoneLinkVerifyRequest', 'phone'),
          code: BuiltValueNullFieldError.checkNotNull(code, r'PhoneLinkVerifyRequest', 'code'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
