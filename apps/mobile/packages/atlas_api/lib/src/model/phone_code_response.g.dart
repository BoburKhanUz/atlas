// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'phone_code_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PhoneCodeResponse extends PhoneCodeResponse {
  @override
  final String phone;
  @override
  final int expiresInSeconds;
  @override
  final int resendAfterSeconds;

  factory _$PhoneCodeResponse([void Function(PhoneCodeResponseBuilder)? updates]) =>
      (PhoneCodeResponseBuilder()..update(updates))._build();

  _$PhoneCodeResponse._({required this.phone, required this.expiresInSeconds, required this.resendAfterSeconds})
    : super._();
  @override
  PhoneCodeResponse rebuild(void Function(PhoneCodeResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PhoneCodeResponseBuilder toBuilder() => PhoneCodeResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PhoneCodeResponse &&
        phone == other.phone &&
        expiresInSeconds == other.expiresInSeconds &&
        resendAfterSeconds == other.resendAfterSeconds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jc(_$hash, expiresInSeconds.hashCode);
    _$hash = $jc(_$hash, resendAfterSeconds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PhoneCodeResponse')
          ..add('phone', phone)
          ..add('expiresInSeconds', expiresInSeconds)
          ..add('resendAfterSeconds', resendAfterSeconds))
        .toString();
  }
}

class PhoneCodeResponseBuilder implements Builder<PhoneCodeResponse, PhoneCodeResponseBuilder> {
  _$PhoneCodeResponse? _$v;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  int? _expiresInSeconds;
  int? get expiresInSeconds => _$this._expiresInSeconds;
  set expiresInSeconds(int? expiresInSeconds) => _$this._expiresInSeconds = expiresInSeconds;

  int? _resendAfterSeconds;
  int? get resendAfterSeconds => _$this._resendAfterSeconds;
  set resendAfterSeconds(int? resendAfterSeconds) => _$this._resendAfterSeconds = resendAfterSeconds;

  PhoneCodeResponseBuilder() {
    PhoneCodeResponse._defaults(this);
  }

  PhoneCodeResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _phone = $v.phone;
      _expiresInSeconds = $v.expiresInSeconds;
      _resendAfterSeconds = $v.resendAfterSeconds;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PhoneCodeResponse other) {
    _$v = other as _$PhoneCodeResponse;
  }

  @override
  void update(void Function(PhoneCodeResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PhoneCodeResponse build() => _build();

  _$PhoneCodeResponse _build() {
    final _$result =
        _$v ??
        _$PhoneCodeResponse._(
          phone: BuiltValueNullFieldError.checkNotNull(phone, r'PhoneCodeResponse', 'phone'),
          expiresInSeconds: BuiltValueNullFieldError.checkNotNull(
            expiresInSeconds,
            r'PhoneCodeResponse',
            'expiresInSeconds',
          ),
          resendAfterSeconds: BuiltValueNullFieldError.checkNotNull(
            resendAfterSeconds,
            r'PhoneCodeResponse',
            'resendAfterSeconds',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
