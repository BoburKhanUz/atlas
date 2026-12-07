// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_version_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppVersionResponse extends AppVersionResponse {
  @override
  final String? minimumVersion;
  @override
  final String? latestVersion;
  @override
  final int? latestBuild;
  @override
  final String? releaseNotes;
  @override
  final String? storeUrl;
  @override
  final AppMaintenance? maintenance;
  @override
  final AppFeatures? features;

  factory _$AppVersionResponse([void Function(AppVersionResponseBuilder)? updates]) =>
      (AppVersionResponseBuilder()..update(updates))._build();

  _$AppVersionResponse._({
    this.minimumVersion,
    this.latestVersion,
    this.latestBuild,
    this.releaseNotes,
    this.storeUrl,
    this.maintenance,
    this.features,
  }) : super._();
  @override
  AppVersionResponse rebuild(void Function(AppVersionResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  AppVersionResponseBuilder toBuilder() => AppVersionResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppVersionResponse &&
        minimumVersion == other.minimumVersion &&
        latestVersion == other.latestVersion &&
        latestBuild == other.latestBuild &&
        releaseNotes == other.releaseNotes &&
        storeUrl == other.storeUrl &&
        maintenance == other.maintenance &&
        features == other.features;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, minimumVersion.hashCode);
    _$hash = $jc(_$hash, latestVersion.hashCode);
    _$hash = $jc(_$hash, latestBuild.hashCode);
    _$hash = $jc(_$hash, releaseNotes.hashCode);
    _$hash = $jc(_$hash, storeUrl.hashCode);
    _$hash = $jc(_$hash, maintenance.hashCode);
    _$hash = $jc(_$hash, features.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppVersionResponse')
          ..add('minimumVersion', minimumVersion)
          ..add('latestVersion', latestVersion)
          ..add('latestBuild', latestBuild)
          ..add('releaseNotes', releaseNotes)
          ..add('storeUrl', storeUrl)
          ..add('maintenance', maintenance)
          ..add('features', features))
        .toString();
  }
}

class AppVersionResponseBuilder implements Builder<AppVersionResponse, AppVersionResponseBuilder> {
  _$AppVersionResponse? _$v;

  String? _minimumVersion;
  String? get minimumVersion => _$this._minimumVersion;
  set minimumVersion(String? minimumVersion) => _$this._minimumVersion = minimumVersion;

  String? _latestVersion;
  String? get latestVersion => _$this._latestVersion;
  set latestVersion(String? latestVersion) => _$this._latestVersion = latestVersion;

  int? _latestBuild;
  int? get latestBuild => _$this._latestBuild;
  set latestBuild(int? latestBuild) => _$this._latestBuild = latestBuild;

  String? _releaseNotes;
  String? get releaseNotes => _$this._releaseNotes;
  set releaseNotes(String? releaseNotes) => _$this._releaseNotes = releaseNotes;

  String? _storeUrl;
  String? get storeUrl => _$this._storeUrl;
  set storeUrl(String? storeUrl) => _$this._storeUrl = storeUrl;

  AppMaintenanceBuilder? _maintenance;
  AppMaintenanceBuilder get maintenance => _$this._maintenance ??= AppMaintenanceBuilder();
  set maintenance(AppMaintenanceBuilder? maintenance) => _$this._maintenance = maintenance;

  AppFeaturesBuilder? _features;
  AppFeaturesBuilder get features => _$this._features ??= AppFeaturesBuilder();
  set features(AppFeaturesBuilder? features) => _$this._features = features;

  AppVersionResponseBuilder() {
    AppVersionResponse._defaults(this);
  }

  AppVersionResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _minimumVersion = $v.minimumVersion;
      _latestVersion = $v.latestVersion;
      _latestBuild = $v.latestBuild;
      _releaseNotes = $v.releaseNotes;
      _storeUrl = $v.storeUrl;
      _maintenance = $v.maintenance?.toBuilder();
      _features = $v.features?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppVersionResponse other) {
    _$v = other as _$AppVersionResponse;
  }

  @override
  void update(void Function(AppVersionResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppVersionResponse build() => _build();

  _$AppVersionResponse _build() {
    _$AppVersionResponse _$result;
    try {
      _$result =
          _$v ??
          _$AppVersionResponse._(
            minimumVersion: minimumVersion,
            latestVersion: latestVersion,
            latestBuild: latestBuild,
            releaseNotes: releaseNotes,
            storeUrl: storeUrl,
            maintenance: _maintenance?.build(),
            features: _features?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'maintenance';
        _maintenance?.build();
        _$failedField = 'features';
        _features?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'AppVersionResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
