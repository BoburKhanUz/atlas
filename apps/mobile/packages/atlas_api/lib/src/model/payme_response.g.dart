// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payme_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PaymeResponseJsonrpcEnum _$paymeResponseJsonrpcEnum_n2period0 = const PaymeResponseJsonrpcEnum._('n2period0');
const PaymeResponseJsonrpcEnum _$paymeResponseJsonrpcEnum_unknownDefaultOpenApi = const PaymeResponseJsonrpcEnum._(
  'unknownDefaultOpenApi',
);

PaymeResponseJsonrpcEnum _$paymeResponseJsonrpcEnumValueOf(String name) {
  switch (name) {
    case 'n2period0':
      return _$paymeResponseJsonrpcEnum_n2period0;
    case 'unknownDefaultOpenApi':
      return _$paymeResponseJsonrpcEnum_unknownDefaultOpenApi;
    default:
      return _$paymeResponseJsonrpcEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PaymeResponseJsonrpcEnum> _$paymeResponseJsonrpcEnumValues = BuiltSet<PaymeResponseJsonrpcEnum>(
  const <PaymeResponseJsonrpcEnum>[
    _$paymeResponseJsonrpcEnum_n2period0,
    _$paymeResponseJsonrpcEnum_unknownDefaultOpenApi,
  ],
);

Serializer<PaymeResponseJsonrpcEnum> _$paymeResponseJsonrpcEnumSerializer = _$PaymeResponseJsonrpcEnumSerializer();

class _$PaymeResponseJsonrpcEnumSerializer implements PrimitiveSerializer<PaymeResponseJsonrpcEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'n2period0': '2.0',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    '2.0': 'n2period0',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PaymeResponseJsonrpcEnum];
  @override
  final String wireName = 'PaymeResponseJsonrpcEnum';

  @override
  Object serialize(
    Serializers serializers,
    PaymeResponseJsonrpcEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PaymeResponseJsonrpcEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PaymeResponseJsonrpcEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PaymeResponse extends PaymeResponse {
  @override
  final PaymeResponseJsonrpcEnum jsonrpc;
  @override
  final JsonObject? id;
  @override
  final JsonObject? result;
  @override
  final PaymeResponseError? error;

  factory _$PaymeResponse([void Function(PaymeResponseBuilder)? updates]) =>
      (PaymeResponseBuilder()..update(updates))._build();

  _$PaymeResponse._({required this.jsonrpc, this.id, this.result, this.error}) : super._();
  @override
  PaymeResponse rebuild(void Function(PaymeResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PaymeResponseBuilder toBuilder() => PaymeResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaymeResponse &&
        jsonrpc == other.jsonrpc &&
        id == other.id &&
        result == other.result &&
        error == other.error;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, jsonrpc.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, result.hashCode);
    _$hash = $jc(_$hash, error.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaymeResponse')
          ..add('jsonrpc', jsonrpc)
          ..add('id', id)
          ..add('result', result)
          ..add('error', error))
        .toString();
  }
}

class PaymeResponseBuilder implements Builder<PaymeResponse, PaymeResponseBuilder> {
  _$PaymeResponse? _$v;

  PaymeResponseJsonrpcEnum? _jsonrpc;
  PaymeResponseJsonrpcEnum? get jsonrpc => _$this._jsonrpc;
  set jsonrpc(PaymeResponseJsonrpcEnum? jsonrpc) => _$this._jsonrpc = jsonrpc;

  JsonObject? _id;
  JsonObject? get id => _$this._id;
  set id(JsonObject? id) => _$this._id = id;

  JsonObject? _result;
  JsonObject? get result => _$this._result;
  set result(JsonObject? result) => _$this._result = result;

  PaymeResponseErrorBuilder? _error;
  PaymeResponseErrorBuilder get error => _$this._error ??= PaymeResponseErrorBuilder();
  set error(PaymeResponseErrorBuilder? error) => _$this._error = error;

  PaymeResponseBuilder() {
    PaymeResponse._defaults(this);
  }

  PaymeResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _jsonrpc = $v.jsonrpc;
      _id = $v.id;
      _result = $v.result;
      _error = $v.error?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaymeResponse other) {
    _$v = other as _$PaymeResponse;
  }

  @override
  void update(void Function(PaymeResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PaymeResponse build() => _build();

  _$PaymeResponse _build() {
    _$PaymeResponse _$result;
    try {
      _$result =
          _$v ??
          _$PaymeResponse._(
            jsonrpc: BuiltValueNullFieldError.checkNotNull(jsonrpc, r'PaymeResponse', 'jsonrpc'),
            id: id,
            result: result,
            error: _error?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'error';
        _error?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PaymeResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
