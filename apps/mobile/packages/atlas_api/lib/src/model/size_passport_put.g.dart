// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_passport_put.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SizePassportPutBodyEnum _$sizePassportPutBodyEnum_woman = const SizePassportPutBodyEnum._('woman');
const SizePassportPutBodyEnum _$sizePassportPutBodyEnum_man = const SizePassportPutBodyEnum._('man');
const SizePassportPutBodyEnum _$sizePassportPutBodyEnum_unknownDefaultOpenApi = const SizePassportPutBodyEnum._(
  'unknownDefaultOpenApi',
);

SizePassportPutBodyEnum _$sizePassportPutBodyEnumValueOf(String name) {
  switch (name) {
    case 'woman':
      return _$sizePassportPutBodyEnum_woman;
    case 'man':
      return _$sizePassportPutBodyEnum_man;
    case 'unknownDefaultOpenApi':
      return _$sizePassportPutBodyEnum_unknownDefaultOpenApi;
    default:
      return _$sizePassportPutBodyEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePassportPutBodyEnum> _$sizePassportPutBodyEnumValues = BuiltSet<SizePassportPutBodyEnum>(
  const <SizePassportPutBodyEnum>[
    _$sizePassportPutBodyEnum_woman,
    _$sizePassportPutBodyEnum_man,
    _$sizePassportPutBodyEnum_unknownDefaultOpenApi,
  ],
);

Serializer<SizePassportPutBodyEnum> _$sizePassportPutBodyEnumSerializer = _$SizePassportPutBodyEnumSerializer();

class _$SizePassportPutBodyEnumSerializer implements PrimitiveSerializer<SizePassportPutBodyEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'woman': 'woman',
    'man': 'man',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'woman': 'woman',
    'man': 'man',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[SizePassportPutBodyEnum];
  @override
  final String wireName = 'SizePassportPutBodyEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePassportPutBodyEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePassportPutBodyEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePassportPutBodyEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePassportPut extends SizePassportPut {
  @override
  final SizePassportPutBodyEnum body;
  @override
  final int? heightCm;
  @override
  final int? chestCm;
  @override
  final int? waistCm;
  @override
  final int? hipsCm;
  @override
  final int? insideLegCm;
  @override
  final num? footCm;

  factory _$SizePassportPut([void Function(SizePassportPutBuilder)? updates]) =>
      (SizePassportPutBuilder()..update(updates))._build();

  _$SizePassportPut._({
    required this.body,
    this.heightCm,
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.insideLegCm,
    this.footCm,
  }) : super._();
  @override
  SizePassportPut rebuild(void Function(SizePassportPutBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizePassportPutBuilder toBuilder() => SizePassportPutBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePassportPut &&
        body == other.body &&
        heightCm == other.heightCm &&
        chestCm == other.chestCm &&
        waistCm == other.waistCm &&
        hipsCm == other.hipsCm &&
        insideLegCm == other.insideLegCm &&
        footCm == other.footCm;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, body.hashCode);
    _$hash = $jc(_$hash, heightCm.hashCode);
    _$hash = $jc(_$hash, chestCm.hashCode);
    _$hash = $jc(_$hash, waistCm.hashCode);
    _$hash = $jc(_$hash, hipsCm.hashCode);
    _$hash = $jc(_$hash, insideLegCm.hashCode);
    _$hash = $jc(_$hash, footCm.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePassportPut')
          ..add('body', body)
          ..add('heightCm', heightCm)
          ..add('chestCm', chestCm)
          ..add('waistCm', waistCm)
          ..add('hipsCm', hipsCm)
          ..add('insideLegCm', insideLegCm)
          ..add('footCm', footCm))
        .toString();
  }
}

class SizePassportPutBuilder implements Builder<SizePassportPut, SizePassportPutBuilder> {
  _$SizePassportPut? _$v;

  SizePassportPutBodyEnum? _body;
  SizePassportPutBodyEnum? get body => _$this._body;
  set body(SizePassportPutBodyEnum? body) => _$this._body = body;

  int? _heightCm;
  int? get heightCm => _$this._heightCm;
  set heightCm(int? heightCm) => _$this._heightCm = heightCm;

  int? _chestCm;
  int? get chestCm => _$this._chestCm;
  set chestCm(int? chestCm) => _$this._chestCm = chestCm;

  int? _waistCm;
  int? get waistCm => _$this._waistCm;
  set waistCm(int? waistCm) => _$this._waistCm = waistCm;

  int? _hipsCm;
  int? get hipsCm => _$this._hipsCm;
  set hipsCm(int? hipsCm) => _$this._hipsCm = hipsCm;

  int? _insideLegCm;
  int? get insideLegCm => _$this._insideLegCm;
  set insideLegCm(int? insideLegCm) => _$this._insideLegCm = insideLegCm;

  num? _footCm;
  num? get footCm => _$this._footCm;
  set footCm(num? footCm) => _$this._footCm = footCm;

  SizePassportPutBuilder() {
    SizePassportPut._defaults(this);
  }

  SizePassportPutBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _body = $v.body;
      _heightCm = $v.heightCm;
      _chestCm = $v.chestCm;
      _waistCm = $v.waistCm;
      _hipsCm = $v.hipsCm;
      _insideLegCm = $v.insideLegCm;
      _footCm = $v.footCm;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePassportPut other) {
    _$v = other as _$SizePassportPut;
  }

  @override
  void update(void Function(SizePassportPutBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePassportPut build() => _build();

  _$SizePassportPut _build() {
    final _$result =
        _$v ??
        _$SizePassportPut._(
          body: BuiltValueNullFieldError.checkNotNull(body, r'SizePassportPut', 'body'),
          heightCm: heightCm,
          chestCm: chestCm,
          waistCm: waistCm,
          hipsCm: hipsCm,
          insideLegCm: insideLegCm,
          footCm: footCm,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
