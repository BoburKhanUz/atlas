// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'method_proof_verify_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MethodProofVerifyRequest extends MethodProofVerifyRequest {
  @override
  final MethodProofChannel channel;
  @override
  final String code;

  factory _$MethodProofVerifyRequest([void Function(MethodProofVerifyRequestBuilder)? updates]) =>
      (MethodProofVerifyRequestBuilder()..update(updates))._build();

  _$MethodProofVerifyRequest._({required this.channel, required this.code}) : super._();
  @override
  MethodProofVerifyRequest rebuild(void Function(MethodProofVerifyRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  MethodProofVerifyRequestBuilder toBuilder() => MethodProofVerifyRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MethodProofVerifyRequest && channel == other.channel && code == other.code;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, channel.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MethodProofVerifyRequest')
          ..add('channel', channel)
          ..add('code', code))
        .toString();
  }
}

class MethodProofVerifyRequestBuilder implements Builder<MethodProofVerifyRequest, MethodProofVerifyRequestBuilder> {
  _$MethodProofVerifyRequest? _$v;

  MethodProofChannel? _channel;
  MethodProofChannel? get channel => _$this._channel;
  set channel(MethodProofChannel? channel) => _$this._channel = channel;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  MethodProofVerifyRequestBuilder() {
    MethodProofVerifyRequest._defaults(this);
  }

  MethodProofVerifyRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _channel = $v.channel;
      _code = $v.code;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MethodProofVerifyRequest other) {
    _$v = other as _$MethodProofVerifyRequest;
  }

  @override
  void update(void Function(MethodProofVerifyRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MethodProofVerifyRequest build() => _build();

  _$MethodProofVerifyRequest _build() {
    final _$result =
        _$v ??
        _$MethodProofVerifyRequest._(
          channel: BuiltValueNullFieldError.checkNotNull(channel, r'MethodProofVerifyRequest', 'channel'),
          code: BuiltValueNullFieldError.checkNotNull(code, r'MethodProofVerifyRequest', 'code'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
