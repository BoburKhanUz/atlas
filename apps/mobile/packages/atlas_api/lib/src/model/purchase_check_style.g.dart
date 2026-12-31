// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_style.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PurchaseCheckStyle extends PurchaseCheckStyle {
  @override
  final bool dislikedStyle;
  @override
  final bool dislikedColor;
  @override
  final bool matches;
  @override
  final String? matchedStyle;
  @override
  final String? label;

  factory _$PurchaseCheckStyle([void Function(PurchaseCheckStyleBuilder)? updates]) =>
      (PurchaseCheckStyleBuilder()..update(updates))._build();

  _$PurchaseCheckStyle._({
    required this.dislikedStyle,
    required this.dislikedColor,
    required this.matches,
    this.matchedStyle,
    this.label,
  }) : super._();
  @override
  PurchaseCheckStyle rebuild(void Function(PurchaseCheckStyleBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckStyleBuilder toBuilder() => PurchaseCheckStyleBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckStyle &&
        dislikedStyle == other.dislikedStyle &&
        dislikedColor == other.dislikedColor &&
        matches == other.matches &&
        matchedStyle == other.matchedStyle &&
        label == other.label;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, dislikedStyle.hashCode);
    _$hash = $jc(_$hash, dislikedColor.hashCode);
    _$hash = $jc(_$hash, matches.hashCode);
    _$hash = $jc(_$hash, matchedStyle.hashCode);
    _$hash = $jc(_$hash, label.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckStyle')
          ..add('dislikedStyle', dislikedStyle)
          ..add('dislikedColor', dislikedColor)
          ..add('matches', matches)
          ..add('matchedStyle', matchedStyle)
          ..add('label', label))
        .toString();
  }
}

class PurchaseCheckStyleBuilder implements Builder<PurchaseCheckStyle, PurchaseCheckStyleBuilder> {
  _$PurchaseCheckStyle? _$v;

  bool? _dislikedStyle;
  bool? get dislikedStyle => _$this._dislikedStyle;
  set dislikedStyle(bool? dislikedStyle) => _$this._dislikedStyle = dislikedStyle;

  bool? _dislikedColor;
  bool? get dislikedColor => _$this._dislikedColor;
  set dislikedColor(bool? dislikedColor) => _$this._dislikedColor = dislikedColor;

  bool? _matches;
  bool? get matches => _$this._matches;
  set matches(bool? matches) => _$this._matches = matches;

  String? _matchedStyle;
  String? get matchedStyle => _$this._matchedStyle;
  set matchedStyle(String? matchedStyle) => _$this._matchedStyle = matchedStyle;

  String? _label;
  String? get label => _$this._label;
  set label(String? label) => _$this._label = label;

  PurchaseCheckStyleBuilder() {
    PurchaseCheckStyle._defaults(this);
  }

  PurchaseCheckStyleBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _dislikedStyle = $v.dislikedStyle;
      _dislikedColor = $v.dislikedColor;
      _matches = $v.matches;
      _matchedStyle = $v.matchedStyle;
      _label = $v.label;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckStyle other) {
    _$v = other as _$PurchaseCheckStyle;
  }

  @override
  void update(void Function(PurchaseCheckStyleBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckStyle build() => _build();

  _$PurchaseCheckStyle _build() {
    final _$result =
        _$v ??
        _$PurchaseCheckStyle._(
          dislikedStyle: BuiltValueNullFieldError.checkNotNull(dislikedStyle, r'PurchaseCheckStyle', 'dislikedStyle'),
          dislikedColor: BuiltValueNullFieldError.checkNotNull(dislikedColor, r'PurchaseCheckStyle', 'dislikedColor'),
          matches: BuiltValueNullFieldError.checkNotNull(matches, r'PurchaseCheckStyle', 'matches'),
          matchedStyle: matchedStyle,
          label: label,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
