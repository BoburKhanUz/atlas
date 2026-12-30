// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'method_proof_code.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MethodProofCode extends MethodProofCode {
  @override
  final MethodProofChannel channel;
  @override
  final String sentTo;
  @override
  final int expiresInSeconds;
  @override
  final int resendAfterSeconds;

  factory _$MethodProofCode([void Function(MethodProofCodeBuilder)? updates]) =>
      (MethodProofCodeBuilder()..update(updates))._build();

  _$MethodProofCode._({
    required this.channel,
    required this.sentTo,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
  }) : super._();
  @override
  MethodProofCode rebuild(void Function(MethodProofCodeBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  MethodProofCodeBuilder toBuilder() => MethodProofCodeBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MethodProofCode &&
        channel == other.channel &&
        sentTo == other.sentTo &&
        expiresInSeconds == other.expiresInSeconds &&
        resendAfterSeconds == other.resendAfterSeconds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, channel.hashCode);
    _$hash = $jc(_$hash, sentTo.hashCode);
    _$hash = $jc(_$hash, expiresInSeconds.hashCode);
    _$hash = $jc(_$hash, resendAfterSeconds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MethodProofCode')
          ..add('channel', channel)
          ..add('sentTo', sentTo)
          ..add('expiresInSeconds', expiresInSeconds)
          ..add('resendAfterSeconds', resendAfterSeconds))
        .toString();
  }
}

class MethodProofCodeBuilder implements Builder<MethodProofCode, MethodProofCodeBuilder> {
  _$MethodProofCode? _$v;

  MethodProofChannel? _channel;
  MethodProofChannel? get channel => _$this._channel;
  set channel(MethodProofChannel? channel) => _$this._channel = channel;

  String? _sentTo;
  String? get sentTo => _$this._sentTo;
  set sentTo(String? sentTo) => _$this._sentTo = sentTo;

  int? _expiresInSeconds;
  int? get expiresInSeconds => _$this._expiresInSeconds;
  set expiresInSeconds(int? expiresInSeconds) => _$this._expiresInSeconds = expiresInSeconds;

  int? _resendAfterSeconds;
  int? get resendAfterSeconds => _$this._resendAfterSeconds;
  set resendAfterSeconds(int? resendAfterSeconds) => _$this._resendAfterSeconds = resendAfterSeconds;

  MethodProofCodeBuilder() {
    MethodProofCode._defaults(this);
  }

  MethodProofCodeBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _channel = $v.channel;
      _sentTo = $v.sentTo;
      _expiresInSeconds = $v.expiresInSeconds;
      _resendAfterSeconds = $v.resendAfterSeconds;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MethodProofCode other) {
    _$v = other as _$MethodProofCode;
  }

  @override
  void update(void Function(MethodProofCodeBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MethodProofCode build() => _build();

  _$MethodProofCode _build() {
    final _$result =
        _$v ??
        _$MethodProofCode._(
          channel: BuiltValueNullFieldError.checkNotNull(channel, r'MethodProofCode', 'channel'),
          sentTo: BuiltValueNullFieldError.checkNotNull(sentTo, r'MethodProofCode', 'sentTo'),
          expiresInSeconds: BuiltValueNullFieldError.checkNotNull(
            expiresInSeconds,
            r'MethodProofCode',
            'expiresInSeconds',
          ),
          resendAfterSeconds: BuiltValueNullFieldError.checkNotNull(
            resendAfterSeconds,
            r'MethodProofCode',
            'resendAfterSeconds',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
