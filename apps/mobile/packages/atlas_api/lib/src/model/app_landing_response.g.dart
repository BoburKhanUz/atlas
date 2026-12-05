// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_landing_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppLandingResponse extends AppLandingResponse {
  @override
  final String? appStore;
  @override
  final String? googlePlay;

  factory _$AppLandingResponse([void Function(AppLandingResponseBuilder)? updates]) =>
      (AppLandingResponseBuilder()..update(updates))._build();

  _$AppLandingResponse._({this.appStore, this.googlePlay}) : super._();
  @override
  AppLandingResponse rebuild(void Function(AppLandingResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  AppLandingResponseBuilder toBuilder() => AppLandingResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppLandingResponse && appStore == other.appStore && googlePlay == other.googlePlay;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, appStore.hashCode);
    _$hash = $jc(_$hash, googlePlay.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppLandingResponse')
          ..add('appStore', appStore)
          ..add('googlePlay', googlePlay))
        .toString();
  }
}

class AppLandingResponseBuilder implements Builder<AppLandingResponse, AppLandingResponseBuilder> {
  _$AppLandingResponse? _$v;

  String? _appStore;
  String? get appStore => _$this._appStore;
  set appStore(String? appStore) => _$this._appStore = appStore;

  String? _googlePlay;
  String? get googlePlay => _$this._googlePlay;
  set googlePlay(String? googlePlay) => _$this._googlePlay = googlePlay;

  AppLandingResponseBuilder() {
    AppLandingResponse._defaults(this);
  }

  AppLandingResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _appStore = $v.appStore;
      _googlePlay = $v.googlePlay;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppLandingResponse other) {
    _$v = other as _$AppLandingResponse;
  }

  @override
  void update(void Function(AppLandingResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppLandingResponse build() => _build();

  _$AppLandingResponse _build() {
    final _$result = _$v ?? _$AppLandingResponse._(appStore: appStore, googlePlay: googlePlay);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
