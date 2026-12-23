// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'webhook_error.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WebhookErrorErrorEnum _$webhookErrorErrorEnum_unauthorized = const WebhookErrorErrorEnum._('unauthorized');
const WebhookErrorErrorEnum _$webhookErrorErrorEnum_badRequest = const WebhookErrorErrorEnum._('badRequest');
const WebhookErrorErrorEnum _$webhookErrorErrorEnum_unavailable = const WebhookErrorErrorEnum._('unavailable');
const WebhookErrorErrorEnum _$webhookErrorErrorEnum_unknownDefaultOpenApi = const WebhookErrorErrorEnum._(
  'unknownDefaultOpenApi',
);

WebhookErrorErrorEnum _$webhookErrorErrorEnumValueOf(String name) {
  switch (name) {
    case 'unauthorized':
      return _$webhookErrorErrorEnum_unauthorized;
    case 'badRequest':
      return _$webhookErrorErrorEnum_badRequest;
    case 'unavailable':
      return _$webhookErrorErrorEnum_unavailable;
    case 'unknownDefaultOpenApi':
      return _$webhookErrorErrorEnum_unknownDefaultOpenApi;
    default:
      return _$webhookErrorErrorEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WebhookErrorErrorEnum> _$webhookErrorErrorEnumValues = BuiltSet<WebhookErrorErrorEnum>(
  const <WebhookErrorErrorEnum>[
    _$webhookErrorErrorEnum_unauthorized,
    _$webhookErrorErrorEnum_badRequest,
    _$webhookErrorErrorEnum_unavailable,
    _$webhookErrorErrorEnum_unknownDefaultOpenApi,
  ],
);

Serializer<WebhookErrorErrorEnum> _$webhookErrorErrorEnumSerializer = _$WebhookErrorErrorEnumSerializer();

class _$WebhookErrorErrorEnumSerializer implements PrimitiveSerializer<WebhookErrorErrorEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'unauthorized': 'unauthorized',
    'badRequest': 'bad_request',
    'unavailable': 'unavailable',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'unauthorized': 'unauthorized',
    'bad_request': 'badRequest',
    'unavailable': 'unavailable',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WebhookErrorErrorEnum];
  @override
  final String wireName = 'WebhookErrorErrorEnum';

  @override
  Object serialize(
    Serializers serializers,
    WebhookErrorErrorEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WebhookErrorErrorEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WebhookErrorErrorEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WebhookError extends WebhookError {
  @override
  final WebhookErrorErrorEnum error;

  factory _$WebhookError([void Function(WebhookErrorBuilder)? updates]) =>
      (WebhookErrorBuilder()..update(updates))._build();

  _$WebhookError._({required this.error}) : super._();
  @override
  WebhookError rebuild(void Function(WebhookErrorBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  WebhookErrorBuilder toBuilder() => WebhookErrorBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WebhookError && error == other.error;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, error.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WebhookError')..add('error', error)).toString();
  }
}

class WebhookErrorBuilder implements Builder<WebhookError, WebhookErrorBuilder> {
  _$WebhookError? _$v;

  WebhookErrorErrorEnum? _error;
  WebhookErrorErrorEnum? get error => _$this._error;
  set error(WebhookErrorErrorEnum? error) => _$this._error = error;

  WebhookErrorBuilder() {
    WebhookError._defaults(this);
  }

  WebhookErrorBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _error = $v.error;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WebhookError other) {
    _$v = other as _$WebhookError;
  }

  @override
  void update(void Function(WebhookErrorBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WebhookError build() => _build();

  _$WebhookError _build() {
    final _$result =
        _$v ?? _$WebhookError._(error: BuiltValueNullFieldError.checkNotNull(error, r'WebhookError', 'error'));
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
