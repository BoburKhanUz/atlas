// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_sign_in_start.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramSignInStart extends TelegramSignInStart {
  @override
  final String attemptId;
  @override
  final String secret;
  @override
  final String url;
  @override
  final int expiresInSeconds;

  factory _$TelegramSignInStart([void Function(TelegramSignInStartBuilder)? updates]) =>
      (TelegramSignInStartBuilder()..update(updates))._build();

  _$TelegramSignInStart._({
    required this.attemptId,
    required this.secret,
    required this.url,
    required this.expiresInSeconds,
  }) : super._();
  @override
  TelegramSignInStart rebuild(void Function(TelegramSignInStartBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  TelegramSignInStartBuilder toBuilder() => TelegramSignInStartBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramSignInStart &&
        attemptId == other.attemptId &&
        secret == other.secret &&
        url == other.url &&
        expiresInSeconds == other.expiresInSeconds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, attemptId.hashCode);
    _$hash = $jc(_$hash, secret.hashCode);
    _$hash = $jc(_$hash, url.hashCode);
    _$hash = $jc(_$hash, expiresInSeconds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramSignInStart')
          ..add('attemptId', attemptId)
          ..add('secret', secret)
          ..add('url', url)
          ..add('expiresInSeconds', expiresInSeconds))
        .toString();
  }
}

class TelegramSignInStartBuilder implements Builder<TelegramSignInStart, TelegramSignInStartBuilder> {
  _$TelegramSignInStart? _$v;

  String? _attemptId;
  String? get attemptId => _$this._attemptId;
  set attemptId(String? attemptId) => _$this._attemptId = attemptId;

  String? _secret;
  String? get secret => _$this._secret;
  set secret(String? secret) => _$this._secret = secret;

  String? _url;
  String? get url => _$this._url;
  set url(String? url) => _$this._url = url;

  int? _expiresInSeconds;
  int? get expiresInSeconds => _$this._expiresInSeconds;
  set expiresInSeconds(int? expiresInSeconds) => _$this._expiresInSeconds = expiresInSeconds;

  TelegramSignInStartBuilder() {
    TelegramSignInStart._defaults(this);
  }

  TelegramSignInStartBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _attemptId = $v.attemptId;
      _secret = $v.secret;
      _url = $v.url;
      _expiresInSeconds = $v.expiresInSeconds;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramSignInStart other) {
    _$v = other as _$TelegramSignInStart;
  }

  @override
  void update(void Function(TelegramSignInStartBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramSignInStart build() => _build();

  _$TelegramSignInStart _build() {
    final _$result =
        _$v ??
        _$TelegramSignInStart._(
          attemptId: BuiltValueNullFieldError.checkNotNull(attemptId, r'TelegramSignInStart', 'attemptId'),
          secret: BuiltValueNullFieldError.checkNotNull(secret, r'TelegramSignInStart', 'secret'),
          url: BuiltValueNullFieldError.checkNotNull(url, r'TelegramSignInStart', 'url'),
          expiresInSeconds: BuiltValueNullFieldError.checkNotNull(
            expiresInSeconds,
            r'TelegramSignInStart',
            'expiresInSeconds',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
