// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_color_fit.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckColorFitFitEnum _$purchaseCheckColorFitFitEnum_recommended = const PurchaseCheckColorFitFitEnum._(
  'recommended',
);
const PurchaseCheckColorFitFitEnum _$purchaseCheckColorFitFitEnum_neutral = const PurchaseCheckColorFitFitEnum._(
  'neutral',
);
const PurchaseCheckColorFitFitEnum _$purchaseCheckColorFitFitEnum_caution = const PurchaseCheckColorFitFitEnum._(
  'caution',
);
const PurchaseCheckColorFitFitEnum _$purchaseCheckColorFitFitEnum_unknownDefaultOpenApi =
    const PurchaseCheckColorFitFitEnum._('unknownDefaultOpenApi');

PurchaseCheckColorFitFitEnum _$purchaseCheckColorFitFitEnumValueOf(String name) {
  switch (name) {
    case 'recommended':
      return _$purchaseCheckColorFitFitEnum_recommended;
    case 'neutral':
      return _$purchaseCheckColorFitFitEnum_neutral;
    case 'caution':
      return _$purchaseCheckColorFitFitEnum_caution;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckColorFitFitEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckColorFitFitEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckColorFitFitEnum> _$purchaseCheckColorFitFitEnumValues =
    BuiltSet<PurchaseCheckColorFitFitEnum>(const <PurchaseCheckColorFitFitEnum>[
      _$purchaseCheckColorFitFitEnum_recommended,
      _$purchaseCheckColorFitFitEnum_neutral,
      _$purchaseCheckColorFitFitEnum_caution,
      _$purchaseCheckColorFitFitEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckColorFitFitEnum> _$purchaseCheckColorFitFitEnumSerializer =
    _$PurchaseCheckColorFitFitEnumSerializer();

class _$PurchaseCheckColorFitFitEnumSerializer implements PrimitiveSerializer<PurchaseCheckColorFitFitEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'recommended': 'recommended',
    'neutral': 'neutral',
    'caution': 'caution',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'recommended': 'recommended',
    'neutral': 'neutral',
    'caution': 'caution',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckColorFitFitEnum];
  @override
  final String wireName = 'PurchaseCheckColorFitFitEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckColorFitFitEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckColorFitFitEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckColorFitFitEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckColorFit extends PurchaseCheckColorFit {
  @override
  final PurchaseCheckColorFitFitEnum? fit;
  @override
  final String? label;
  @override
  final bool locked;
  @override
  final bool hasProfile;

  factory _$PurchaseCheckColorFit([void Function(PurchaseCheckColorFitBuilder)? updates]) =>
      (PurchaseCheckColorFitBuilder()..update(updates))._build();

  _$PurchaseCheckColorFit._({this.fit, this.label, required this.locked, required this.hasProfile}) : super._();
  @override
  PurchaseCheckColorFit rebuild(void Function(PurchaseCheckColorFitBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckColorFitBuilder toBuilder() => PurchaseCheckColorFitBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckColorFit &&
        fit == other.fit &&
        label == other.label &&
        locked == other.locked &&
        hasProfile == other.hasProfile;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, fit.hashCode);
    _$hash = $jc(_$hash, label.hashCode);
    _$hash = $jc(_$hash, locked.hashCode);
    _$hash = $jc(_$hash, hasProfile.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckColorFit')
          ..add('fit', fit)
          ..add('label', label)
          ..add('locked', locked)
          ..add('hasProfile', hasProfile))
        .toString();
  }
}

class PurchaseCheckColorFitBuilder implements Builder<PurchaseCheckColorFit, PurchaseCheckColorFitBuilder> {
  _$PurchaseCheckColorFit? _$v;

  PurchaseCheckColorFitFitEnum? _fit;
  PurchaseCheckColorFitFitEnum? get fit => _$this._fit;
  set fit(PurchaseCheckColorFitFitEnum? fit) => _$this._fit = fit;

  String? _label;
  String? get label => _$this._label;
  set label(String? label) => _$this._label = label;

  bool? _locked;
  bool? get locked => _$this._locked;
  set locked(bool? locked) => _$this._locked = locked;

  bool? _hasProfile;
  bool? get hasProfile => _$this._hasProfile;
  set hasProfile(bool? hasProfile) => _$this._hasProfile = hasProfile;

  PurchaseCheckColorFitBuilder() {
    PurchaseCheckColorFit._defaults(this);
  }

  PurchaseCheckColorFitBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _fit = $v.fit;
      _label = $v.label;
      _locked = $v.locked;
      _hasProfile = $v.hasProfile;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckColorFit other) {
    _$v = other as _$PurchaseCheckColorFit;
  }

  @override
  void update(void Function(PurchaseCheckColorFitBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckColorFit build() => _build();

  _$PurchaseCheckColorFit _build() {
    final _$result =
        _$v ??
        _$PurchaseCheckColorFit._(
          fit: fit,
          label: label,
          locked: BuiltValueNullFieldError.checkNotNull(locked, r'PurchaseCheckColorFit', 'locked'),
          hasProfile: BuiltValueNullFieldError.checkNotNull(hasProfile, r'PurchaseCheckColorFit', 'hasProfile'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
