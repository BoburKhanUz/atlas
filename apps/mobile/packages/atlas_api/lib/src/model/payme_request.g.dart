// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payme_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PaymeRequest extends PaymeRequest {
  @override
  final String? jsonrpc;
  @override
  final JsonObject? id;
  @override
  final String method;
  @override
  final JsonObject params;

  factory _$PaymeRequest([void Function(PaymeRequestBuilder)? updates]) =>
      (PaymeRequestBuilder()..update(updates))._build();

  _$PaymeRequest._({this.jsonrpc, this.id, required this.method, required this.params}) : super._();
  @override
  PaymeRequest rebuild(void Function(PaymeRequestBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PaymeRequestBuilder toBuilder() => PaymeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaymeRequest &&
        jsonrpc == other.jsonrpc &&
        id == other.id &&
        method == other.method &&
        params == other.params;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, jsonrpc.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, method.hashCode);
    _$hash = $jc(_$hash, params.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaymeRequest')
          ..add('jsonrpc', jsonrpc)
          ..add('id', id)
          ..add('method', method)
          ..add('params', params))
        .toString();
  }
}

class PaymeRequestBuilder implements Builder<PaymeRequest, PaymeRequestBuilder> {
  _$PaymeRequest? _$v;

  String? _jsonrpc;
  String? get jsonrpc => _$this._jsonrpc;
  set jsonrpc(String? jsonrpc) => _$this._jsonrpc = jsonrpc;

  JsonObject? _id;
  JsonObject? get id => _$this._id;
  set id(JsonObject? id) => _$this._id = id;

  String? _method;
  String? get method => _$this._method;
  set method(String? method) => _$this._method = method;

  JsonObject? _params;
  JsonObject? get params => _$this._params;
  set params(JsonObject? params) => _$this._params = params;

  PaymeRequestBuilder() {
    PaymeRequest._defaults(this);
  }

  PaymeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _jsonrpc = $v.jsonrpc;
      _id = $v.id;
      _method = $v.method;
      _params = $v.params;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaymeRequest other) {
    _$v = other as _$PaymeRequest;
  }

  @override
  void update(void Function(PaymeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PaymeRequest build() => _build();

  _$PaymeRequest _build() {
    final _$result =
        _$v ??
        _$PaymeRequest._(
          jsonrpc: jsonrpc,
          id: id,
          method: BuiltValueNullFieldError.checkNotNull(method, r'PaymeRequest', 'method'),
          params: BuiltValueNullFieldError.checkNotNull(params, r'PaymeRequest', 'params'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
