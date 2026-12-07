// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'phone_link_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PhoneLinkResponse extends PhoneLinkResponse {
  @override
  final String phone;

  factory _$PhoneLinkResponse([void Function(PhoneLinkResponseBuilder)? updates]) =>
      (PhoneLinkResponseBuilder()..update(updates))._build();

  _$PhoneLinkResponse._({required this.phone}) : super._();
  @override
  PhoneLinkResponse rebuild(void Function(PhoneLinkResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PhoneLinkResponseBuilder toBuilder() => PhoneLinkResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PhoneLinkResponse && phone == other.phone;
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
    return (newBuiltValueToStringHelper(r'PhoneLinkResponse')..add('phone', phone)).toString();
  }
}

class PhoneLinkResponseBuilder implements Builder<PhoneLinkResponse, PhoneLinkResponseBuilder> {
  _$PhoneLinkResponse? _$v;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  PhoneLinkResponseBuilder() {
    PhoneLinkResponse._defaults(this);
  }

  PhoneLinkResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _phone = $v.phone;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PhoneLinkResponse other) {
    _$v = other as _$PhoneLinkResponse;
  }

  @override
  void update(void Function(PhoneLinkResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PhoneLinkResponse build() => _build();

  _$PhoneLinkResponse _build() {
    final _$result =
        _$v ??
        _$PhoneLinkResponse._(phone: BuiltValueNullFieldError.checkNotNull(phone, r'PhoneLinkResponse', 'phone'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
