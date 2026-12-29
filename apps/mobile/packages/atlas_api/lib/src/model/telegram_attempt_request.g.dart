// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_attempt_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramAttemptRequest extends TelegramAttemptRequest {
  @override
  final String attemptId;
  @override
  final String secret;

  factory _$TelegramAttemptRequest([void Function(TelegramAttemptRequestBuilder)? updates]) =>
      (TelegramAttemptRequestBuilder()..update(updates))._build();

  _$TelegramAttemptRequest._({required this.attemptId, required this.secret}) : super._();
  @override
  TelegramAttemptRequest rebuild(void Function(TelegramAttemptRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  TelegramAttemptRequestBuilder toBuilder() => TelegramAttemptRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramAttemptRequest && attemptId == other.attemptId && secret == other.secret;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, attemptId.hashCode);
    _$hash = $jc(_$hash, secret.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramAttemptRequest')
          ..add('attemptId', attemptId)
          ..add('secret', secret))
        .toString();
  }
}

class TelegramAttemptRequestBuilder implements Builder<TelegramAttemptRequest, TelegramAttemptRequestBuilder> {
  _$TelegramAttemptRequest? _$v;

  String? _attemptId;
  String? get attemptId => _$this._attemptId;
  set attemptId(String? attemptId) => _$this._attemptId = attemptId;

  String? _secret;
  String? get secret => _$this._secret;
  set secret(String? secret) => _$this._secret = secret;

  TelegramAttemptRequestBuilder() {
    TelegramAttemptRequest._defaults(this);
  }

  TelegramAttemptRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _attemptId = $v.attemptId;
      _secret = $v.secret;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramAttemptRequest other) {
    _$v = other as _$TelegramAttemptRequest;
  }

  @override
  void update(void Function(TelegramAttemptRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramAttemptRequest build() => _build();

  _$TelegramAttemptRequest _build() {
    final _$result =
        _$v ??
        _$TelegramAttemptRequest._(
          attemptId: BuiltValueNullFieldError.checkNotNull(attemptId, r'TelegramAttemptRequest', 'attemptId'),
          secret: BuiltValueNullFieldError.checkNotNull(secret, r'TelegramAttemptRequest', 'secret'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
