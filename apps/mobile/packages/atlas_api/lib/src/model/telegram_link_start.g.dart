// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_link_start.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramLinkStart extends TelegramLinkStart {
  @override
  final String url;
  @override
  final int expiresInSeconds;

  factory _$TelegramLinkStart([void Function(TelegramLinkStartBuilder)? updates]) =>
      (TelegramLinkStartBuilder()..update(updates))._build();

  _$TelegramLinkStart._({required this.url, required this.expiresInSeconds}) : super._();
  @override
  TelegramLinkStart rebuild(void Function(TelegramLinkStartBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  TelegramLinkStartBuilder toBuilder() => TelegramLinkStartBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramLinkStart && url == other.url && expiresInSeconds == other.expiresInSeconds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, url.hashCode);
    _$hash = $jc(_$hash, expiresInSeconds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramLinkStart')
          ..add('url', url)
          ..add('expiresInSeconds', expiresInSeconds))
        .toString();
  }
}

class TelegramLinkStartBuilder implements Builder<TelegramLinkStart, TelegramLinkStartBuilder> {
  _$TelegramLinkStart? _$v;

  String? _url;
  String? get url => _$this._url;
  set url(String? url) => _$this._url = url;

  int? _expiresInSeconds;
  int? get expiresInSeconds => _$this._expiresInSeconds;
  set expiresInSeconds(int? expiresInSeconds) => _$this._expiresInSeconds = expiresInSeconds;

  TelegramLinkStartBuilder() {
    TelegramLinkStart._defaults(this);
  }

  TelegramLinkStartBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _url = $v.url;
      _expiresInSeconds = $v.expiresInSeconds;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramLinkStart other) {
    _$v = other as _$TelegramLinkStart;
  }

  @override
  void update(void Function(TelegramLinkStartBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramLinkStart build() => _build();

  _$TelegramLinkStart _build() {
    final _$result =
        _$v ??
        _$TelegramLinkStart._(
          url: BuiltValueNullFieldError.checkNotNull(url, r'TelegramLinkStart', 'url'),
          expiresInSeconds: BuiltValueNullFieldError.checkNotNull(
            expiresInSeconds,
            r'TelegramLinkStart',
            'expiresInSeconds',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
