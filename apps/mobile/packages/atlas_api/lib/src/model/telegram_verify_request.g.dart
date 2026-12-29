// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_verify_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramVerifyRequest extends TelegramVerifyRequest {
  @override
  final String attemptId;
  @override
  final String secret;
  @override
  final String code;
  @override
  final String? deviceName;

  factory _$TelegramVerifyRequest([void Function(TelegramVerifyRequestBuilder)? updates]) =>
      (TelegramVerifyRequestBuilder()..update(updates))._build();

  _$TelegramVerifyRequest._({required this.attemptId, required this.secret, required this.code, this.deviceName})
    : super._();
  @override
  TelegramVerifyRequest rebuild(void Function(TelegramVerifyRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  TelegramVerifyRequestBuilder toBuilder() => TelegramVerifyRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramVerifyRequest &&
        attemptId == other.attemptId &&
        secret == other.secret &&
        code == other.code &&
        deviceName == other.deviceName;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, attemptId.hashCode);
    _$hash = $jc(_$hash, secret.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, deviceName.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramVerifyRequest')
          ..add('attemptId', attemptId)
          ..add('secret', secret)
          ..add('code', code)
          ..add('deviceName', deviceName))
        .toString();
  }
}

class TelegramVerifyRequestBuilder implements Builder<TelegramVerifyRequest, TelegramVerifyRequestBuilder> {
  _$TelegramVerifyRequest? _$v;

  String? _attemptId;
  String? get attemptId => _$this._attemptId;
  set attemptId(String? attemptId) => _$this._attemptId = attemptId;

  String? _secret;
  String? get secret => _$this._secret;
  set secret(String? secret) => _$this._secret = secret;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  String? _deviceName;
  String? get deviceName => _$this._deviceName;
  set deviceName(String? deviceName) => _$this._deviceName = deviceName;

  TelegramVerifyRequestBuilder() {
    TelegramVerifyRequest._defaults(this);
  }

  TelegramVerifyRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _attemptId = $v.attemptId;
      _secret = $v.secret;
      _code = $v.code;
      _deviceName = $v.deviceName;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramVerifyRequest other) {
    _$v = other as _$TelegramVerifyRequest;
  }

  @override
  void update(void Function(TelegramVerifyRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramVerifyRequest build() => _build();

  _$TelegramVerifyRequest _build() {
    final _$result =
        _$v ??
        _$TelegramVerifyRequest._(
          attemptId: BuiltValueNullFieldError.checkNotNull(attemptId, r'TelegramVerifyRequest', 'attemptId'),
          secret: BuiltValueNullFieldError.checkNotNull(secret, r'TelegramVerifyRequest', 'secret'),
          code: BuiltValueNullFieldError.checkNotNull(code, r'TelegramVerifyRequest', 'code'),
          deviceName: deviceName,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
