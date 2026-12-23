// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'restore_purchases_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const RestorePurchasesRequestPlatformEnum _$restorePurchasesRequestPlatformEnum_android =
    const RestorePurchasesRequestPlatformEnum._('android');
const RestorePurchasesRequestPlatformEnum _$restorePurchasesRequestPlatformEnum_ios =
    const RestorePurchasesRequestPlatformEnum._('ios');
const RestorePurchasesRequestPlatformEnum _$restorePurchasesRequestPlatformEnum_unknownDefaultOpenApi =
    const RestorePurchasesRequestPlatformEnum._('unknownDefaultOpenApi');

RestorePurchasesRequestPlatformEnum _$restorePurchasesRequestPlatformEnumValueOf(String name) {
  switch (name) {
    case 'android':
      return _$restorePurchasesRequestPlatformEnum_android;
    case 'ios':
      return _$restorePurchasesRequestPlatformEnum_ios;
    case 'unknownDefaultOpenApi':
      return _$restorePurchasesRequestPlatformEnum_unknownDefaultOpenApi;
    default:
      return _$restorePurchasesRequestPlatformEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<RestorePurchasesRequestPlatformEnum> _$restorePurchasesRequestPlatformEnumValues =
    BuiltSet<RestorePurchasesRequestPlatformEnum>(const <RestorePurchasesRequestPlatformEnum>[
      _$restorePurchasesRequestPlatformEnum_android,
      _$restorePurchasesRequestPlatformEnum_ios,
      _$restorePurchasesRequestPlatformEnum_unknownDefaultOpenApi,
    ]);

Serializer<RestorePurchasesRequestPlatformEnum> _$restorePurchasesRequestPlatformEnumSerializer =
    _$RestorePurchasesRequestPlatformEnumSerializer();

class _$RestorePurchasesRequestPlatformEnumSerializer
    implements PrimitiveSerializer<RestorePurchasesRequestPlatformEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'android': 'android',
    'ios': 'ios',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'android': 'android',
    'ios': 'ios',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[RestorePurchasesRequestPlatformEnum];
  @override
  final String wireName = 'RestorePurchasesRequestPlatformEnum';

  @override
  Object serialize(
    Serializers serializers,
    RestorePurchasesRequestPlatformEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  RestorePurchasesRequestPlatformEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => RestorePurchasesRequestPlatformEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$RestorePurchasesRequest extends RestorePurchasesRequest {
  @override
  final RestorePurchasesRequestPlatformEnum platform;
  @override
  final BuiltList<RestorePurchase> purchases;

  factory _$RestorePurchasesRequest([void Function(RestorePurchasesRequestBuilder)? updates]) =>
      (RestorePurchasesRequestBuilder()..update(updates))._build();

  _$RestorePurchasesRequest._({required this.platform, required this.purchases}) : super._();
  @override
  RestorePurchasesRequest rebuild(void Function(RestorePurchasesRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  RestorePurchasesRequestBuilder toBuilder() => RestorePurchasesRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RestorePurchasesRequest && platform == other.platform && purchases == other.purchases;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, platform.hashCode);
    _$hash = $jc(_$hash, purchases.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'RestorePurchasesRequest')
          ..add('platform', platform)
          ..add('purchases', purchases))
        .toString();
  }
}

class RestorePurchasesRequestBuilder implements Builder<RestorePurchasesRequest, RestorePurchasesRequestBuilder> {
  _$RestorePurchasesRequest? _$v;

  RestorePurchasesRequestPlatformEnum? _platform;
  RestorePurchasesRequestPlatformEnum? get platform => _$this._platform;
  set platform(RestorePurchasesRequestPlatformEnum? platform) => _$this._platform = platform;

  ListBuilder<RestorePurchase>? _purchases;
  ListBuilder<RestorePurchase> get purchases => _$this._purchases ??= ListBuilder<RestorePurchase>();
  set purchases(ListBuilder<RestorePurchase>? purchases) => _$this._purchases = purchases;

  RestorePurchasesRequestBuilder() {
    RestorePurchasesRequest._defaults(this);
  }

  RestorePurchasesRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _platform = $v.platform;
      _purchases = $v.purchases.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RestorePurchasesRequest other) {
    _$v = other as _$RestorePurchasesRequest;
  }

  @override
  void update(void Function(RestorePurchasesRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RestorePurchasesRequest build() => _build();

  _$RestorePurchasesRequest _build() {
    _$RestorePurchasesRequest _$result;
    try {
      _$result =
          _$v ??
          _$RestorePurchasesRequest._(
            platform: BuiltValueNullFieldError.checkNotNull(platform, r'RestorePurchasesRequest', 'platform'),
            purchases: purchases.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'purchases';
        purchases.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'RestorePurchasesRequest', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
