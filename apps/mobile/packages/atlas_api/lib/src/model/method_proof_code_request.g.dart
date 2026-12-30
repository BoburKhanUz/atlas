// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'method_proof_code_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MethodProofCodeRequest extends MethodProofCodeRequest {
  @override
  final MethodProofChannel channel;

  factory _$MethodProofCodeRequest([void Function(MethodProofCodeRequestBuilder)? updates]) =>
      (MethodProofCodeRequestBuilder()..update(updates))._build();

  _$MethodProofCodeRequest._({required this.channel}) : super._();
  @override
  MethodProofCodeRequest rebuild(void Function(MethodProofCodeRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  MethodProofCodeRequestBuilder toBuilder() => MethodProofCodeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MethodProofCodeRequest && channel == other.channel;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, channel.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MethodProofCodeRequest')..add('channel', channel)).toString();
  }
}

class MethodProofCodeRequestBuilder implements Builder<MethodProofCodeRequest, MethodProofCodeRequestBuilder> {
  _$MethodProofCodeRequest? _$v;

  MethodProofChannel? _channel;
  MethodProofChannel? get channel => _$this._channel;
  set channel(MethodProofChannel? channel) => _$this._channel = channel;

  MethodProofCodeRequestBuilder() {
    MethodProofCodeRequest._defaults(this);
  }

  MethodProofCodeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _channel = $v.channel;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MethodProofCodeRequest other) {
    _$v = other as _$MethodProofCodeRequest;
  }

  @override
  void update(void Function(MethodProofCodeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MethodProofCodeRequest build() => _build();

  _$MethodProofCodeRequest _build() {
    final _$result =
        _$v ??
        _$MethodProofCodeRequest._(
          channel: BuiltValueNullFieldError.checkNotNull(channel, r'MethodProofCodeRequest', 'channel'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
