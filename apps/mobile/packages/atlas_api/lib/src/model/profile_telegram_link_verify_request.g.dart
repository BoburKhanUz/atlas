// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_telegram_link_verify_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ProfileTelegramLinkVerifyRequest extends ProfileTelegramLinkVerifyRequest {
  @override
  final String code;

  factory _$ProfileTelegramLinkVerifyRequest([void Function(ProfileTelegramLinkVerifyRequestBuilder)? updates]) =>
      (ProfileTelegramLinkVerifyRequestBuilder()..update(updates))._build();

  _$ProfileTelegramLinkVerifyRequest._({required this.code}) : super._();
  @override
  ProfileTelegramLinkVerifyRequest rebuild(void Function(ProfileTelegramLinkVerifyRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  ProfileTelegramLinkVerifyRequestBuilder toBuilder() => ProfileTelegramLinkVerifyRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ProfileTelegramLinkVerifyRequest && code == other.code;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ProfileTelegramLinkVerifyRequest')..add('code', code)).toString();
  }
}

class ProfileTelegramLinkVerifyRequestBuilder
    implements Builder<ProfileTelegramLinkVerifyRequest, ProfileTelegramLinkVerifyRequestBuilder> {
  _$ProfileTelegramLinkVerifyRequest? _$v;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  ProfileTelegramLinkVerifyRequestBuilder() {
    ProfileTelegramLinkVerifyRequest._defaults(this);
  }

  ProfileTelegramLinkVerifyRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _code = $v.code;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ProfileTelegramLinkVerifyRequest other) {
    _$v = other as _$ProfileTelegramLinkVerifyRequest;
  }

  @override
  void update(void Function(ProfileTelegramLinkVerifyRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ProfileTelegramLinkVerifyRequest build() => _build();

  _$ProfileTelegramLinkVerifyRequest _build() {
    final _$result =
        _$v ??
        _$ProfileTelegramLinkVerifyRequest._(
          code: BuiltValueNullFieldError.checkNotNull(code, r'ProfileTelegramLinkVerifyRequest', 'code'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
