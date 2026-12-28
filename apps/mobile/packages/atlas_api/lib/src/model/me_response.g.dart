// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const MeResponseAgeStatusEnum _$meResponseAgeStatusEnum_ok = const MeResponseAgeStatusEnum._('ok');
const MeResponseAgeStatusEnum _$meResponseAgeStatusEnum_missing = const MeResponseAgeStatusEnum._('missing');
const MeResponseAgeStatusEnum _$meResponseAgeStatusEnum_underAge = const MeResponseAgeStatusEnum._('underAge');
const MeResponseAgeStatusEnum _$meResponseAgeStatusEnum_unknownDefaultOpenApi = const MeResponseAgeStatusEnum._(
  'unknownDefaultOpenApi',
);

MeResponseAgeStatusEnum _$meResponseAgeStatusEnumValueOf(String name) {
  switch (name) {
    case 'ok':
      return _$meResponseAgeStatusEnum_ok;
    case 'missing':
      return _$meResponseAgeStatusEnum_missing;
    case 'underAge':
      return _$meResponseAgeStatusEnum_underAge;
    case 'unknownDefaultOpenApi':
      return _$meResponseAgeStatusEnum_unknownDefaultOpenApi;
    default:
      return _$meResponseAgeStatusEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<MeResponseAgeStatusEnum> _$meResponseAgeStatusEnumValues = BuiltSet<MeResponseAgeStatusEnum>(
  const <MeResponseAgeStatusEnum>[
    _$meResponseAgeStatusEnum_ok,
    _$meResponseAgeStatusEnum_missing,
    _$meResponseAgeStatusEnum_underAge,
    _$meResponseAgeStatusEnum_unknownDefaultOpenApi,
  ],
);

Serializer<MeResponseAgeStatusEnum> _$meResponseAgeStatusEnumSerializer = _$MeResponseAgeStatusEnumSerializer();

class _$MeResponseAgeStatusEnumSerializer implements PrimitiveSerializer<MeResponseAgeStatusEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'ok': 'ok',
    'missing': 'missing',
    'underAge': 'under_age',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'ok': 'ok',
    'missing': 'missing',
    'under_age': 'underAge',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[MeResponseAgeStatusEnum];
  @override
  final String wireName = 'MeResponseAgeStatusEnum';

  @override
  Object serialize(
    Serializers serializers,
    MeResponseAgeStatusEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  MeResponseAgeStatusEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => MeResponseAgeStatusEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$MeResponse extends MeResponse {
  @override
  final bool consentRequired;
  @override
  final MeResponseAgeStatusEnum? ageStatus;
  @override
  final MeUser user;

  factory _$MeResponse([void Function(MeResponseBuilder)? updates]) => (MeResponseBuilder()..update(updates))._build();

  _$MeResponse._({required this.consentRequired, this.ageStatus, required this.user}) : super._();
  @override
  MeResponse rebuild(void Function(MeResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  MeResponseBuilder toBuilder() => MeResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MeResponse &&
        consentRequired == other.consentRequired &&
        ageStatus == other.ageStatus &&
        user == other.user;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, consentRequired.hashCode);
    _$hash = $jc(_$hash, ageStatus.hashCode);
    _$hash = $jc(_$hash, user.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MeResponse')
          ..add('consentRequired', consentRequired)
          ..add('ageStatus', ageStatus)
          ..add('user', user))
        .toString();
  }
}

class MeResponseBuilder implements Builder<MeResponse, MeResponseBuilder> {
  _$MeResponse? _$v;

  bool? _consentRequired;
  bool? get consentRequired => _$this._consentRequired;
  set consentRequired(bool? consentRequired) => _$this._consentRequired = consentRequired;

  MeResponseAgeStatusEnum? _ageStatus;
  MeResponseAgeStatusEnum? get ageStatus => _$this._ageStatus;
  set ageStatus(MeResponseAgeStatusEnum? ageStatus) => _$this._ageStatus = ageStatus;

  MeUserBuilder? _user;
  MeUserBuilder get user => _$this._user ??= MeUserBuilder();
  set user(MeUserBuilder? user) => _$this._user = user;

  MeResponseBuilder() {
    MeResponse._defaults(this);
  }

  MeResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _consentRequired = $v.consentRequired;
      _ageStatus = $v.ageStatus;
      _user = $v.user.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MeResponse other) {
    _$v = other as _$MeResponse;
  }

  @override
  void update(void Function(MeResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MeResponse build() => _build();

  _$MeResponse _build() {
    _$MeResponse _$result;
    try {
      _$result =
          _$v ??
          _$MeResponse._(
            consentRequired: BuiltValueNullFieldError.checkNotNull(consentRequired, r'MeResponse', 'consentRequired'),
            ageStatus: ageStatus,
            user: user.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'user';
        user.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'MeResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
