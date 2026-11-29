// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_version_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppVersionResponse extends AppVersionResponse {
  @override
  final String? minimumVersion;

  factory _$AppVersionResponse([void Function(AppVersionResponseBuilder)? updates]) =>
      (AppVersionResponseBuilder()..update(updates))._build();

  _$AppVersionResponse._({this.minimumVersion}) : super._();
  @override
  AppVersionResponse rebuild(void Function(AppVersionResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  AppVersionResponseBuilder toBuilder() => AppVersionResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppVersionResponse && minimumVersion == other.minimumVersion;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, minimumVersion.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppVersionResponse')..add('minimumVersion', minimumVersion)).toString();
  }
}

class AppVersionResponseBuilder implements Builder<AppVersionResponse, AppVersionResponseBuilder> {
  _$AppVersionResponse? _$v;

  String? _minimumVersion;
  String? get minimumVersion => _$this._minimumVersion;
  set minimumVersion(String? minimumVersion) => _$this._minimumVersion = minimumVersion;

  AppVersionResponseBuilder() {
    AppVersionResponse._defaults(this);
  }

  AppVersionResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _minimumVersion = $v.minimumVersion;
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
    final _$result = _$v ?? _$AppVersionResponse._(minimumVersion: minimumVersion);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
