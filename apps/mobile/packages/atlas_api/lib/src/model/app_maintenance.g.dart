// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_maintenance.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppMaintenance extends AppMaintenance {
  @override
  final bool active;
  @override
  final String? message;
  @override
  final DateTime? startsAt;
  @override
  final DateTime? endsAt;

  factory _$AppMaintenance([void Function(AppMaintenanceBuilder)? updates]) =>
      (AppMaintenanceBuilder()..update(updates))._build();

  _$AppMaintenance._({required this.active, this.message, this.startsAt, this.endsAt}) : super._();
  @override
  AppMaintenance rebuild(void Function(AppMaintenanceBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  AppMaintenanceBuilder toBuilder() => AppMaintenanceBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppMaintenance &&
        active == other.active &&
        message == other.message &&
        startsAt == other.startsAt &&
        endsAt == other.endsAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, active.hashCode);
    _$hash = $jc(_$hash, message.hashCode);
    _$hash = $jc(_$hash, startsAt.hashCode);
    _$hash = $jc(_$hash, endsAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppMaintenance')
          ..add('active', active)
          ..add('message', message)
          ..add('startsAt', startsAt)
          ..add('endsAt', endsAt))
        .toString();
  }
}

class AppMaintenanceBuilder implements Builder<AppMaintenance, AppMaintenanceBuilder> {
  _$AppMaintenance? _$v;

  bool? _active;
  bool? get active => _$this._active;
  set active(bool? active) => _$this._active = active;

  String? _message;
  String? get message => _$this._message;
  set message(String? message) => _$this._message = message;

  DateTime? _startsAt;
  DateTime? get startsAt => _$this._startsAt;
  set startsAt(DateTime? startsAt) => _$this._startsAt = startsAt;

  DateTime? _endsAt;
  DateTime? get endsAt => _$this._endsAt;
  set endsAt(DateTime? endsAt) => _$this._endsAt = endsAt;

  AppMaintenanceBuilder() {
    AppMaintenance._defaults(this);
  }

  AppMaintenanceBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _active = $v.active;
      _message = $v.message;
      _startsAt = $v.startsAt;
      _endsAt = $v.endsAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppMaintenance other) {
    _$v = other as _$AppMaintenance;
  }

  @override
  void update(void Function(AppMaintenanceBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppMaintenance build() => _build();

  _$AppMaintenance _build() {
    final _$result =
        _$v ??
        _$AppMaintenance._(
          active: BuiltValueNullFieldError.checkNotNull(active, r'AppMaintenance', 'active'),
          message: message,
          startsAt: startsAt,
          endsAt: endsAt,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
