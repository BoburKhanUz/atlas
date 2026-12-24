// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_occasion.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_work =
    const PurchaseCheckOccasionOccasionEnum._('work');
const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_wedding =
    const PurchaseCheckOccasionOccasionEnum._('wedding');
const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_date =
    const PurchaseCheckOccasionOccasionEnum._('date');
const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_travel =
    const PurchaseCheckOccasionOccasionEnum._('travel');
const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_casual =
    const PurchaseCheckOccasionOccasionEnum._('casual');
const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_other =
    const PurchaseCheckOccasionOccasionEnum._('other');
const PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnum_unknownDefaultOpenApi =
    const PurchaseCheckOccasionOccasionEnum._('unknownDefaultOpenApi');

PurchaseCheckOccasionOccasionEnum _$purchaseCheckOccasionOccasionEnumValueOf(String name) {
  switch (name) {
    case 'work':
      return _$purchaseCheckOccasionOccasionEnum_work;
    case 'wedding':
      return _$purchaseCheckOccasionOccasionEnum_wedding;
    case 'date':
      return _$purchaseCheckOccasionOccasionEnum_date;
    case 'travel':
      return _$purchaseCheckOccasionOccasionEnum_travel;
    case 'casual':
      return _$purchaseCheckOccasionOccasionEnum_casual;
    case 'other':
      return _$purchaseCheckOccasionOccasionEnum_other;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckOccasionOccasionEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckOccasionOccasionEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckOccasionOccasionEnum> _$purchaseCheckOccasionOccasionEnumValues =
    BuiltSet<PurchaseCheckOccasionOccasionEnum>(const <PurchaseCheckOccasionOccasionEnum>[
      _$purchaseCheckOccasionOccasionEnum_work,
      _$purchaseCheckOccasionOccasionEnum_wedding,
      _$purchaseCheckOccasionOccasionEnum_date,
      _$purchaseCheckOccasionOccasionEnum_travel,
      _$purchaseCheckOccasionOccasionEnum_casual,
      _$purchaseCheckOccasionOccasionEnum_other,
      _$purchaseCheckOccasionOccasionEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckOccasionOccasionEnum> _$purchaseCheckOccasionOccasionEnumSerializer =
    _$PurchaseCheckOccasionOccasionEnumSerializer();

class _$PurchaseCheckOccasionOccasionEnumSerializer implements PrimitiveSerializer<PurchaseCheckOccasionOccasionEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'work': 'work',
    'wedding': 'wedding',
    'date': 'date',
    'travel': 'travel',
    'casual': 'casual',
    'other': 'other',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'work': 'work',
    'wedding': 'wedding',
    'date': 'date',
    'travel': 'travel',
    'casual': 'casual',
    'other': 'other',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckOccasionOccasionEnum];
  @override
  final String wireName = 'PurchaseCheckOccasionOccasionEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckOccasionOccasionEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckOccasionOccasionEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckOccasionOccasionEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckOccasion extends PurchaseCheckOccasion {
  @override
  final PurchaseCheckOccasionOccasionEnum occasion;
  @override
  final int count;

  factory _$PurchaseCheckOccasion([void Function(PurchaseCheckOccasionBuilder)? updates]) =>
      (PurchaseCheckOccasionBuilder()..update(updates))._build();

  _$PurchaseCheckOccasion._({required this.occasion, required this.count}) : super._();
  @override
  PurchaseCheckOccasion rebuild(void Function(PurchaseCheckOccasionBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckOccasionBuilder toBuilder() => PurchaseCheckOccasionBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckOccasion && occasion == other.occasion && count == other.count;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, occasion.hashCode);
    _$hash = $jc(_$hash, count.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckOccasion')
          ..add('occasion', occasion)
          ..add('count', count))
        .toString();
  }
}

class PurchaseCheckOccasionBuilder implements Builder<PurchaseCheckOccasion, PurchaseCheckOccasionBuilder> {
  _$PurchaseCheckOccasion? _$v;

  PurchaseCheckOccasionOccasionEnum? _occasion;
  PurchaseCheckOccasionOccasionEnum? get occasion => _$this._occasion;
  set occasion(PurchaseCheckOccasionOccasionEnum? occasion) => _$this._occasion = occasion;

  int? _count;
  int? get count => _$this._count;
  set count(int? count) => _$this._count = count;

  PurchaseCheckOccasionBuilder() {
    PurchaseCheckOccasion._defaults(this);
  }

  PurchaseCheckOccasionBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _occasion = $v.occasion;
      _count = $v.count;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckOccasion other) {
    _$v = other as _$PurchaseCheckOccasion;
  }

  @override
  void update(void Function(PurchaseCheckOccasionBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckOccasion build() => _build();

  _$PurchaseCheckOccasion _build() {
    final _$result =
        _$v ??
        _$PurchaseCheckOccasion._(
          occasion: BuiltValueNullFieldError.checkNotNull(occasion, r'PurchaseCheckOccasion', 'occasion'),
          count: BuiltValueNullFieldError.checkNotNull(count, r'PurchaseCheckOccasion', 'count'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
