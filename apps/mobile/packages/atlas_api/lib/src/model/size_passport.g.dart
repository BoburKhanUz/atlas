// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_passport.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SizePassportBodyEnum _$sizePassportBodyEnum_woman = const SizePassportBodyEnum._('woman');
const SizePassportBodyEnum _$sizePassportBodyEnum_man = const SizePassportBodyEnum._('man');
const SizePassportBodyEnum _$sizePassportBodyEnum_unknownDefaultOpenApi = const SizePassportBodyEnum._(
  'unknownDefaultOpenApi',
);

SizePassportBodyEnum _$sizePassportBodyEnumValueOf(String name) {
  switch (name) {
    case 'woman':
      return _$sizePassportBodyEnum_woman;
    case 'man':
      return _$sizePassportBodyEnum_man;
    case 'unknownDefaultOpenApi':
      return _$sizePassportBodyEnum_unknownDefaultOpenApi;
    default:
      return _$sizePassportBodyEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePassportBodyEnum> _$sizePassportBodyEnumValues = BuiltSet<SizePassportBodyEnum>(
  const <SizePassportBodyEnum>[
    _$sizePassportBodyEnum_woman,
    _$sizePassportBodyEnum_man,
    _$sizePassportBodyEnum_unknownDefaultOpenApi,
  ],
);

Serializer<SizePassportBodyEnum> _$sizePassportBodyEnumSerializer = _$SizePassportBodyEnumSerializer();

class _$SizePassportBodyEnumSerializer implements PrimitiveSerializer<SizePassportBodyEnum> {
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
  final Iterable<Type> types = const <Type>[SizePassportBodyEnum];
  @override
  final String wireName = 'SizePassportBodyEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePassportBodyEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePassportBodyEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePassportBodyEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePassport extends SizePassport {
  @override
  final SizePassportBodyEnum body;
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
  @override
  final SizeSet sizes;

  factory _$SizePassport([void Function(SizePassportBuilder)? updates]) =>
      (SizePassportBuilder()..update(updates))._build();

  _$SizePassport._({
    required this.body,
    this.heightCm,
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.insideLegCm,
    this.footCm,
    required this.sizes,
  }) : super._();
  @override
  SizePassport rebuild(void Function(SizePassportBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizePassportBuilder toBuilder() => SizePassportBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePassport &&
        body == other.body &&
        heightCm == other.heightCm &&
        chestCm == other.chestCm &&
        waistCm == other.waistCm &&
        hipsCm == other.hipsCm &&
        insideLegCm == other.insideLegCm &&
        footCm == other.footCm &&
        sizes == other.sizes;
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
    _$hash = $jc(_$hash, sizes.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePassport')
          ..add('body', body)
          ..add('heightCm', heightCm)
          ..add('chestCm', chestCm)
          ..add('waistCm', waistCm)
          ..add('hipsCm', hipsCm)
          ..add('insideLegCm', insideLegCm)
          ..add('footCm', footCm)
          ..add('sizes', sizes))
        .toString();
  }
}

class SizePassportBuilder implements Builder<SizePassport, SizePassportBuilder> {
  _$SizePassport? _$v;

  SizePassportBodyEnum? _body;
  SizePassportBodyEnum? get body => _$this._body;
  set body(SizePassportBodyEnum? body) => _$this._body = body;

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

  SizeSetBuilder? _sizes;
  SizeSetBuilder get sizes => _$this._sizes ??= SizeSetBuilder();
  set sizes(SizeSetBuilder? sizes) => _$this._sizes = sizes;

  SizePassportBuilder() {
    SizePassport._defaults(this);
  }

  SizePassportBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _body = $v.body;
      _heightCm = $v.heightCm;
      _chestCm = $v.chestCm;
      _waistCm = $v.waistCm;
      _hipsCm = $v.hipsCm;
      _insideLegCm = $v.insideLegCm;
      _footCm = $v.footCm;
      _sizes = $v.sizes.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePassport other) {
    _$v = other as _$SizePassport;
  }

  @override
  void update(void Function(SizePassportBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePassport build() => _build();

  _$SizePassport _build() {
    _$SizePassport _$result;
    try {
      _$result =
          _$v ??
          _$SizePassport._(
            body: BuiltValueNullFieldError.checkNotNull(body, r'SizePassport', 'body'),
            heightCm: heightCm,
            chestCm: chestCm,
            waistCm: waistCm,
            hipsCm: hipsCm,
            insideLegCm: insideLegCm,
            footCm: footCm,
            sizes: sizes.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'sizes';
        sizes.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SizePassport', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
