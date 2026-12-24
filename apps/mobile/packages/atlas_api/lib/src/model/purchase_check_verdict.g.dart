// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_verdict.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckVerdictLevelEnum _$purchaseCheckVerdictLevelEnum_worthIt = const PurchaseCheckVerdictLevelEnum._(
  'worthIt',
);
const PurchaseCheckVerdictLevelEnum _$purchaseCheckVerdictLevelEnum_think = const PurchaseCheckVerdictLevelEnum._(
  'think',
);
const PurchaseCheckVerdictLevelEnum _$purchaseCheckVerdictLevelEnum_skip = const PurchaseCheckVerdictLevelEnum._(
  'skip',
);
const PurchaseCheckVerdictLevelEnum _$purchaseCheckVerdictLevelEnum_unknownDefaultOpenApi =
    const PurchaseCheckVerdictLevelEnum._('unknownDefaultOpenApi');

PurchaseCheckVerdictLevelEnum _$purchaseCheckVerdictLevelEnumValueOf(String name) {
  switch (name) {
    case 'worthIt':
      return _$purchaseCheckVerdictLevelEnum_worthIt;
    case 'think':
      return _$purchaseCheckVerdictLevelEnum_think;
    case 'skip':
      return _$purchaseCheckVerdictLevelEnum_skip;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckVerdictLevelEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckVerdictLevelEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckVerdictLevelEnum> _$purchaseCheckVerdictLevelEnumValues =
    BuiltSet<PurchaseCheckVerdictLevelEnum>(const <PurchaseCheckVerdictLevelEnum>[
      _$purchaseCheckVerdictLevelEnum_worthIt,
      _$purchaseCheckVerdictLevelEnum_think,
      _$purchaseCheckVerdictLevelEnum_skip,
      _$purchaseCheckVerdictLevelEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckVerdictLevelEnum> _$purchaseCheckVerdictLevelEnumSerializer =
    _$PurchaseCheckVerdictLevelEnumSerializer();

class _$PurchaseCheckVerdictLevelEnumSerializer implements PrimitiveSerializer<PurchaseCheckVerdictLevelEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'worthIt': 'worth_it',
    'think': 'think',
    'skip': 'skip',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'worth_it': 'worthIt',
    'think': 'think',
    'skip': 'skip',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckVerdictLevelEnum];
  @override
  final String wireName = 'PurchaseCheckVerdictLevelEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckVerdictLevelEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckVerdictLevelEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckVerdictLevelEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckVerdict extends PurchaseCheckVerdict {
  @override
  final PurchaseCheckVerdictLevelEnum level;
  @override
  final String label;
  @override
  final BuiltList<PurchaseCheckVerdictReason> reasons;

  factory _$PurchaseCheckVerdict([void Function(PurchaseCheckVerdictBuilder)? updates]) =>
      (PurchaseCheckVerdictBuilder()..update(updates))._build();

  _$PurchaseCheckVerdict._({required this.level, required this.label, required this.reasons}) : super._();
  @override
  PurchaseCheckVerdict rebuild(void Function(PurchaseCheckVerdictBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckVerdictBuilder toBuilder() => PurchaseCheckVerdictBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckVerdict && level == other.level && label == other.label && reasons == other.reasons;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, level.hashCode);
    _$hash = $jc(_$hash, label.hashCode);
    _$hash = $jc(_$hash, reasons.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckVerdict')
          ..add('level', level)
          ..add('label', label)
          ..add('reasons', reasons))
        .toString();
  }
}

class PurchaseCheckVerdictBuilder implements Builder<PurchaseCheckVerdict, PurchaseCheckVerdictBuilder> {
  _$PurchaseCheckVerdict? _$v;

  PurchaseCheckVerdictLevelEnum? _level;
  PurchaseCheckVerdictLevelEnum? get level => _$this._level;
  set level(PurchaseCheckVerdictLevelEnum? level) => _$this._level = level;

  String? _label;
  String? get label => _$this._label;
  set label(String? label) => _$this._label = label;

  ListBuilder<PurchaseCheckVerdictReason>? _reasons;
  ListBuilder<PurchaseCheckVerdictReason> get reasons => _$this._reasons ??= ListBuilder<PurchaseCheckVerdictReason>();
  set reasons(ListBuilder<PurchaseCheckVerdictReason>? reasons) => _$this._reasons = reasons;

  PurchaseCheckVerdictBuilder() {
    PurchaseCheckVerdict._defaults(this);
  }

  PurchaseCheckVerdictBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _level = $v.level;
      _label = $v.label;
      _reasons = $v.reasons.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckVerdict other) {
    _$v = other as _$PurchaseCheckVerdict;
  }

  @override
  void update(void Function(PurchaseCheckVerdictBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckVerdict build() => _build();

  _$PurchaseCheckVerdict _build() {
    _$PurchaseCheckVerdict _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckVerdict._(
            level: BuiltValueNullFieldError.checkNotNull(level, r'PurchaseCheckVerdict', 'level'),
            label: BuiltValueNullFieldError.checkNotNull(label, r'PurchaseCheckVerdict', 'label'),
            reasons: reasons.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'reasons';
        reasons.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckVerdict', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
