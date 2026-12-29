// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_notifications.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramNotifications extends TelegramNotifications {
  @override
  final bool newSignIn;
  @override
  final bool premium;
  @override
  final bool garmentAnalysis;
  @override
  final bool morningOutfit;
  @override
  final String morningTime;
  @override
  final TelegramCity? morningCity;

  factory _$TelegramNotifications([void Function(TelegramNotificationsBuilder)? updates]) =>
      (TelegramNotificationsBuilder()..update(updates))._build();

  _$TelegramNotifications._({
    required this.newSignIn,
    required this.premium,
    required this.garmentAnalysis,
    required this.morningOutfit,
    required this.morningTime,
    this.morningCity,
  }) : super._();
  @override
  TelegramNotifications rebuild(void Function(TelegramNotificationsBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  TelegramNotificationsBuilder toBuilder() => TelegramNotificationsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramNotifications &&
        newSignIn == other.newSignIn &&
        premium == other.premium &&
        garmentAnalysis == other.garmentAnalysis &&
        morningOutfit == other.morningOutfit &&
        morningTime == other.morningTime &&
        morningCity == other.morningCity;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, newSignIn.hashCode);
    _$hash = $jc(_$hash, premium.hashCode);
    _$hash = $jc(_$hash, garmentAnalysis.hashCode);
    _$hash = $jc(_$hash, morningOutfit.hashCode);
    _$hash = $jc(_$hash, morningTime.hashCode);
    _$hash = $jc(_$hash, morningCity.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramNotifications')
          ..add('newSignIn', newSignIn)
          ..add('premium', premium)
          ..add('garmentAnalysis', garmentAnalysis)
          ..add('morningOutfit', morningOutfit)
          ..add('morningTime', morningTime)
          ..add('morningCity', morningCity))
        .toString();
  }
}

class TelegramNotificationsBuilder implements Builder<TelegramNotifications, TelegramNotificationsBuilder> {
  _$TelegramNotifications? _$v;

  bool? _newSignIn;
  bool? get newSignIn => _$this._newSignIn;
  set newSignIn(bool? newSignIn) => _$this._newSignIn = newSignIn;

  bool? _premium;
  bool? get premium => _$this._premium;
  set premium(bool? premium) => _$this._premium = premium;

  bool? _garmentAnalysis;
  bool? get garmentAnalysis => _$this._garmentAnalysis;
  set garmentAnalysis(bool? garmentAnalysis) => _$this._garmentAnalysis = garmentAnalysis;

  bool? _morningOutfit;
  bool? get morningOutfit => _$this._morningOutfit;
  set morningOutfit(bool? morningOutfit) => _$this._morningOutfit = morningOutfit;

  String? _morningTime;
  String? get morningTime => _$this._morningTime;
  set morningTime(String? morningTime) => _$this._morningTime = morningTime;

  TelegramCity? _morningCity;
  TelegramCity? get morningCity => _$this._morningCity;
  set morningCity(TelegramCity? morningCity) => _$this._morningCity = morningCity;

  TelegramNotificationsBuilder() {
    TelegramNotifications._defaults(this);
  }

  TelegramNotificationsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _newSignIn = $v.newSignIn;
      _premium = $v.premium;
      _garmentAnalysis = $v.garmentAnalysis;
      _morningOutfit = $v.morningOutfit;
      _morningTime = $v.morningTime;
      _morningCity = $v.morningCity;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramNotifications other) {
    _$v = other as _$TelegramNotifications;
  }

  @override
  void update(void Function(TelegramNotificationsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramNotifications build() => _build();

  _$TelegramNotifications _build() {
    final _$result =
        _$v ??
        _$TelegramNotifications._(
          newSignIn: BuiltValueNullFieldError.checkNotNull(newSignIn, r'TelegramNotifications', 'newSignIn'),
          premium: BuiltValueNullFieldError.checkNotNull(premium, r'TelegramNotifications', 'premium'),
          garmentAnalysis: BuiltValueNullFieldError.checkNotNull(
            garmentAnalysis,
            r'TelegramNotifications',
            'garmentAnalysis',
          ),
          morningOutfit: BuiltValueNullFieldError.checkNotNull(
            morningOutfit,
            r'TelegramNotifications',
            'morningOutfit',
          ),
          morningTime: BuiltValueNullFieldError.checkNotNull(morningTime, r'TelegramNotifications', 'morningTime'),
          morningCity: morningCity,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
