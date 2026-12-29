// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_notice_kinds.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramNoticeKinds extends TelegramNoticeKinds {
  @override
  final bool newSignIn;
  @override
  final bool premium;
  @override
  final bool morningOutfit;
  @override
  final bool garmentAnalysis;

  factory _$TelegramNoticeKinds([void Function(TelegramNoticeKindsBuilder)? updates]) =>
      (TelegramNoticeKindsBuilder()..update(updates))._build();

  _$TelegramNoticeKinds._({
    required this.newSignIn,
    required this.premium,
    required this.morningOutfit,
    required this.garmentAnalysis,
  }) : super._();
  @override
  TelegramNoticeKinds rebuild(void Function(TelegramNoticeKindsBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  TelegramNoticeKindsBuilder toBuilder() => TelegramNoticeKindsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramNoticeKinds &&
        newSignIn == other.newSignIn &&
        premium == other.premium &&
        morningOutfit == other.morningOutfit &&
        garmentAnalysis == other.garmentAnalysis;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, newSignIn.hashCode);
    _$hash = $jc(_$hash, premium.hashCode);
    _$hash = $jc(_$hash, morningOutfit.hashCode);
    _$hash = $jc(_$hash, garmentAnalysis.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramNoticeKinds')
          ..add('newSignIn', newSignIn)
          ..add('premium', premium)
          ..add('morningOutfit', morningOutfit)
          ..add('garmentAnalysis', garmentAnalysis))
        .toString();
  }
}

class TelegramNoticeKindsBuilder implements Builder<TelegramNoticeKinds, TelegramNoticeKindsBuilder> {
  _$TelegramNoticeKinds? _$v;

  bool? _newSignIn;
  bool? get newSignIn => _$this._newSignIn;
  set newSignIn(bool? newSignIn) => _$this._newSignIn = newSignIn;

  bool? _premium;
  bool? get premium => _$this._premium;
  set premium(bool? premium) => _$this._premium = premium;

  bool? _morningOutfit;
  bool? get morningOutfit => _$this._morningOutfit;
  set morningOutfit(bool? morningOutfit) => _$this._morningOutfit = morningOutfit;

  bool? _garmentAnalysis;
  bool? get garmentAnalysis => _$this._garmentAnalysis;
  set garmentAnalysis(bool? garmentAnalysis) => _$this._garmentAnalysis = garmentAnalysis;

  TelegramNoticeKindsBuilder() {
    TelegramNoticeKinds._defaults(this);
  }

  TelegramNoticeKindsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _newSignIn = $v.newSignIn;
      _premium = $v.premium;
      _morningOutfit = $v.morningOutfit;
      _garmentAnalysis = $v.garmentAnalysis;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramNoticeKinds other) {
    _$v = other as _$TelegramNoticeKinds;
  }

  @override
  void update(void Function(TelegramNoticeKindsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramNoticeKinds build() => _build();

  _$TelegramNoticeKinds _build() {
    final _$result =
        _$v ??
        _$TelegramNoticeKinds._(
          newSignIn: BuiltValueNullFieldError.checkNotNull(newSignIn, r'TelegramNoticeKinds', 'newSignIn'),
          premium: BuiltValueNullFieldError.checkNotNull(premium, r'TelegramNoticeKinds', 'premium'),
          morningOutfit: BuiltValueNullFieldError.checkNotNull(morningOutfit, r'TelegramNoticeKinds', 'morningOutfit'),
          garmentAnalysis: BuiltValueNullFieldError.checkNotNull(
            garmentAnalysis,
            r'TelegramNoticeKinds',
            'garmentAnalysis',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
