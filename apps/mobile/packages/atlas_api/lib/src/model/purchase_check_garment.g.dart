// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_garment.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PurchaseCheckGarment extends PurchaseCheckGarment {
  @override
  final String name;
  @override
  final String category;
  @override
  final String? subcategory;
  @override
  final BuiltList<String> colors;
  @override
  final String? pattern;
  @override
  final String? material;
  @override
  final String? sleeveLength;
  @override
  final String? fit;
  @override
  final String? style;
  @override
  final BuiltList<String> season;
  @override
  final String? gender;
  @override
  final String? formality;
  @override
  final BuiltMap<String, num> confidences;
  @override
  final bool wasCorrected;
  @override
  final BuiltList<CorrectionLogEntry> correctionLog;

  factory _$PurchaseCheckGarment([void Function(PurchaseCheckGarmentBuilder)? updates]) =>
      (PurchaseCheckGarmentBuilder()..update(updates))._build();

  _$PurchaseCheckGarment._({
    required this.name,
    required this.category,
    this.subcategory,
    required this.colors,
    this.pattern,
    this.material,
    this.sleeveLength,
    this.fit,
    this.style,
    required this.season,
    this.gender,
    this.formality,
    required this.confidences,
    required this.wasCorrected,
    required this.correctionLog,
  }) : super._();
  @override
  PurchaseCheckGarment rebuild(void Function(PurchaseCheckGarmentBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckGarmentBuilder toBuilder() => PurchaseCheckGarmentBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckGarment &&
        name == other.name &&
        category == other.category &&
        subcategory == other.subcategory &&
        colors == other.colors &&
        pattern == other.pattern &&
        material == other.material &&
        sleeveLength == other.sleeveLength &&
        fit == other.fit &&
        style == other.style &&
        season == other.season &&
        gender == other.gender &&
        formality == other.formality &&
        confidences == other.confidences &&
        wasCorrected == other.wasCorrected &&
        correctionLog == other.correctionLog;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, category.hashCode);
    _$hash = $jc(_$hash, subcategory.hashCode);
    _$hash = $jc(_$hash, colors.hashCode);
    _$hash = $jc(_$hash, pattern.hashCode);
    _$hash = $jc(_$hash, material.hashCode);
    _$hash = $jc(_$hash, sleeveLength.hashCode);
    _$hash = $jc(_$hash, fit.hashCode);
    _$hash = $jc(_$hash, style.hashCode);
    _$hash = $jc(_$hash, season.hashCode);
    _$hash = $jc(_$hash, gender.hashCode);
    _$hash = $jc(_$hash, formality.hashCode);
    _$hash = $jc(_$hash, confidences.hashCode);
    _$hash = $jc(_$hash, wasCorrected.hashCode);
    _$hash = $jc(_$hash, correctionLog.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckGarment')
          ..add('name', name)
          ..add('category', category)
          ..add('subcategory', subcategory)
          ..add('colors', colors)
          ..add('pattern', pattern)
          ..add('material', material)
          ..add('sleeveLength', sleeveLength)
          ..add('fit', fit)
          ..add('style', style)
          ..add('season', season)
          ..add('gender', gender)
          ..add('formality', formality)
          ..add('confidences', confidences)
          ..add('wasCorrected', wasCorrected)
          ..add('correctionLog', correctionLog))
        .toString();
  }
}

class PurchaseCheckGarmentBuilder implements Builder<PurchaseCheckGarment, PurchaseCheckGarmentBuilder> {
  _$PurchaseCheckGarment? _$v;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  String? _category;
  String? get category => _$this._category;
  set category(String? category) => _$this._category = category;

  String? _subcategory;
  String? get subcategory => _$this._subcategory;
  set subcategory(String? subcategory) => _$this._subcategory = subcategory;

  ListBuilder<String>? _colors;
  ListBuilder<String> get colors => _$this._colors ??= ListBuilder<String>();
  set colors(ListBuilder<String>? colors) => _$this._colors = colors;

  String? _pattern;
  String? get pattern => _$this._pattern;
  set pattern(String? pattern) => _$this._pattern = pattern;

  String? _material;
  String? get material => _$this._material;
  set material(String? material) => _$this._material = material;

  String? _sleeveLength;
  String? get sleeveLength => _$this._sleeveLength;
  set sleeveLength(String? sleeveLength) => _$this._sleeveLength = sleeveLength;

  String? _fit;
  String? get fit => _$this._fit;
  set fit(String? fit) => _$this._fit = fit;

  String? _style;
  String? get style => _$this._style;
  set style(String? style) => _$this._style = style;

  ListBuilder<String>? _season;
  ListBuilder<String> get season => _$this._season ??= ListBuilder<String>();
  set season(ListBuilder<String>? season) => _$this._season = season;

  String? _gender;
  String? get gender => _$this._gender;
  set gender(String? gender) => _$this._gender = gender;

  String? _formality;
  String? get formality => _$this._formality;
  set formality(String? formality) => _$this._formality = formality;

  MapBuilder<String, num>? _confidences;
  MapBuilder<String, num> get confidences => _$this._confidences ??= MapBuilder<String, num>();
  set confidences(MapBuilder<String, num>? confidences) => _$this._confidences = confidences;

  bool? _wasCorrected;
  bool? get wasCorrected => _$this._wasCorrected;
  set wasCorrected(bool? wasCorrected) => _$this._wasCorrected = wasCorrected;

  ListBuilder<CorrectionLogEntry>? _correctionLog;
  ListBuilder<CorrectionLogEntry> get correctionLog => _$this._correctionLog ??= ListBuilder<CorrectionLogEntry>();
  set correctionLog(ListBuilder<CorrectionLogEntry>? correctionLog) => _$this._correctionLog = correctionLog;

  PurchaseCheckGarmentBuilder() {
    PurchaseCheckGarment._defaults(this);
  }

  PurchaseCheckGarmentBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _name = $v.name;
      _category = $v.category;
      _subcategory = $v.subcategory;
      _colors = $v.colors.toBuilder();
      _pattern = $v.pattern;
      _material = $v.material;
      _sleeveLength = $v.sleeveLength;
      _fit = $v.fit;
      _style = $v.style;
      _season = $v.season.toBuilder();
      _gender = $v.gender;
      _formality = $v.formality;
      _confidences = $v.confidences.toBuilder();
      _wasCorrected = $v.wasCorrected;
      _correctionLog = $v.correctionLog.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckGarment other) {
    _$v = other as _$PurchaseCheckGarment;
  }

  @override
  void update(void Function(PurchaseCheckGarmentBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckGarment build() => _build();

  _$PurchaseCheckGarment _build() {
    _$PurchaseCheckGarment _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckGarment._(
            name: BuiltValueNullFieldError.checkNotNull(name, r'PurchaseCheckGarment', 'name'),
            category: BuiltValueNullFieldError.checkNotNull(category, r'PurchaseCheckGarment', 'category'),
            subcategory: subcategory,
            colors: colors.build(),
            pattern: pattern,
            material: material,
            sleeveLength: sleeveLength,
            fit: fit,
            style: style,
            season: season.build(),
            gender: gender,
            formality: formality,
            confidences: confidences.build(),
            wasCorrected: BuiltValueNullFieldError.checkNotNull(wasCorrected, r'PurchaseCheckGarment', 'wasCorrected'),
            correctionLog: correctionLog.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'colors';
        colors.build();

        _$failedField = 'season';
        season.build();

        _$failedField = 'confidences';
        confidences.build();

        _$failedField = 'correctionLog';
        correctionLog.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckGarment', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
