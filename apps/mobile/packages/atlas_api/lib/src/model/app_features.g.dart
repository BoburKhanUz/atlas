// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_features.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppFeatures extends AppFeatures {
  @override
  final bool stylist;
  @override
  final bool colorProfile;
  @override
  final bool? smsSignIn;
  @override
  final bool? telegramSignIn;
  @override
  final bool? emailSignIn;
  @override
  final bool? emailVerification;
  @override
  final bool? buyingAdvisor;
  @override
  final bool? telegramNotifications;
  @override
  final bool? demoSignIn;

  factory _$AppFeatures([void Function(AppFeaturesBuilder)? updates]) =>
      (AppFeaturesBuilder()..update(updates))._build();

  _$AppFeatures._({
    required this.stylist,
    required this.colorProfile,
    this.smsSignIn,
    this.telegramSignIn,
    this.emailSignIn,
    this.emailVerification,
    this.buyingAdvisor,
    this.telegramNotifications,
    this.demoSignIn,
  }) : super._();
  @override
  AppFeatures rebuild(void Function(AppFeaturesBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  AppFeaturesBuilder toBuilder() => AppFeaturesBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppFeatures &&
        stylist == other.stylist &&
        colorProfile == other.colorProfile &&
        smsSignIn == other.smsSignIn &&
        telegramSignIn == other.telegramSignIn &&
        emailSignIn == other.emailSignIn &&
        emailVerification == other.emailVerification &&
        buyingAdvisor == other.buyingAdvisor &&
        telegramNotifications == other.telegramNotifications &&
        demoSignIn == other.demoSignIn;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, stylist.hashCode);
    _$hash = $jc(_$hash, colorProfile.hashCode);
    _$hash = $jc(_$hash, smsSignIn.hashCode);
    _$hash = $jc(_$hash, telegramSignIn.hashCode);
    _$hash = $jc(_$hash, emailSignIn.hashCode);
    _$hash = $jc(_$hash, emailVerification.hashCode);
    _$hash = $jc(_$hash, buyingAdvisor.hashCode);
    _$hash = $jc(_$hash, telegramNotifications.hashCode);
    _$hash = $jc(_$hash, demoSignIn.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppFeatures')
          ..add('stylist', stylist)
          ..add('colorProfile', colorProfile)
          ..add('smsSignIn', smsSignIn)
          ..add('telegramSignIn', telegramSignIn)
          ..add('emailSignIn', emailSignIn)
          ..add('emailVerification', emailVerification)
          ..add('buyingAdvisor', buyingAdvisor)
          ..add('telegramNotifications', telegramNotifications)
          ..add('demoSignIn', demoSignIn))
        .toString();
  }
}

class AppFeaturesBuilder implements Builder<AppFeatures, AppFeaturesBuilder> {
  _$AppFeatures? _$v;

  bool? _stylist;
  bool? get stylist => _$this._stylist;
  set stylist(bool? stylist) => _$this._stylist = stylist;

  bool? _colorProfile;
  bool? get colorProfile => _$this._colorProfile;
  set colorProfile(bool? colorProfile) => _$this._colorProfile = colorProfile;

  bool? _smsSignIn;
  bool? get smsSignIn => _$this._smsSignIn;
  set smsSignIn(bool? smsSignIn) => _$this._smsSignIn = smsSignIn;

  bool? _telegramSignIn;
  bool? get telegramSignIn => _$this._telegramSignIn;
  set telegramSignIn(bool? telegramSignIn) => _$this._telegramSignIn = telegramSignIn;

  bool? _emailSignIn;
  bool? get emailSignIn => _$this._emailSignIn;
  set emailSignIn(bool? emailSignIn) => _$this._emailSignIn = emailSignIn;

  bool? _emailVerification;
  bool? get emailVerification => _$this._emailVerification;
  set emailVerification(bool? emailVerification) => _$this._emailVerification = emailVerification;

  bool? _buyingAdvisor;
  bool? get buyingAdvisor => _$this._buyingAdvisor;
  set buyingAdvisor(bool? buyingAdvisor) => _$this._buyingAdvisor = buyingAdvisor;

  bool? _telegramNotifications;
  bool? get telegramNotifications => _$this._telegramNotifications;
  set telegramNotifications(bool? telegramNotifications) => _$this._telegramNotifications = telegramNotifications;

  bool? _demoSignIn;
  bool? get demoSignIn => _$this._demoSignIn;
  set demoSignIn(bool? demoSignIn) => _$this._demoSignIn = demoSignIn;

  AppFeaturesBuilder() {
    AppFeatures._defaults(this);
  }

  AppFeaturesBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _stylist = $v.stylist;
      _colorProfile = $v.colorProfile;
      _smsSignIn = $v.smsSignIn;
      _telegramSignIn = $v.telegramSignIn;
      _emailSignIn = $v.emailSignIn;
      _emailVerification = $v.emailVerification;
      _buyingAdvisor = $v.buyingAdvisor;
      _telegramNotifications = $v.telegramNotifications;
      _demoSignIn = $v.demoSignIn;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppFeatures other) {
    _$v = other as _$AppFeatures;
  }

  @override
  void update(void Function(AppFeaturesBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppFeatures build() => _build();

  _$AppFeatures _build() {
    final _$result =
        _$v ??
        _$AppFeatures._(
          stylist: BuiltValueNullFieldError.checkNotNull(stylist, r'AppFeatures', 'stylist'),
          colorProfile: BuiltValueNullFieldError.checkNotNull(colorProfile, r'AppFeatures', 'colorProfile'),
          smsSignIn: smsSignIn,
          telegramSignIn: telegramSignIn,
          emailSignIn: emailSignIn,
          emailVerification: emailVerification,
          buyingAdvisor: buyingAdvisor,
          telegramNotifications: telegramNotifications,
          demoSignIn: demoSignIn,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
