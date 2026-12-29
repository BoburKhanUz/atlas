// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'consent.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$Consent extends Consent {
  @override
  final ConsentKind kind;
  @override
  final bool granted;
  @override
  final String? version;
  @override
  final DateTime? grantedAt;
  @override
  final DateTime? withdrawnAt;

  factory _$Consent([void Function(ConsentBuilder)? updates]) => (ConsentBuilder()..update(updates))._build();

  _$Consent._({required this.kind, required this.granted, this.version, this.grantedAt, this.withdrawnAt}) : super._();
  @override
  Consent rebuild(void Function(ConsentBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  ConsentBuilder toBuilder() => ConsentBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is Consent &&
        kind == other.kind &&
        granted == other.granted &&
        version == other.version &&
        grantedAt == other.grantedAt &&
        withdrawnAt == other.withdrawnAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, kind.hashCode);
    _$hash = $jc(_$hash, granted.hashCode);
    _$hash = $jc(_$hash, version.hashCode);
    _$hash = $jc(_$hash, grantedAt.hashCode);
    _$hash = $jc(_$hash, withdrawnAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'Consent')
          ..add('kind', kind)
          ..add('granted', granted)
          ..add('version', version)
          ..add('grantedAt', grantedAt)
          ..add('withdrawnAt', withdrawnAt))
        .toString();
  }
}

class ConsentBuilder implements Builder<Consent, ConsentBuilder> {
  _$Consent? _$v;

  ConsentKind? _kind;
  ConsentKind? get kind => _$this._kind;
  set kind(ConsentKind? kind) => _$this._kind = kind;

  bool? _granted;
  bool? get granted => _$this._granted;
  set granted(bool? granted) => _$this._granted = granted;

  String? _version;
  String? get version => _$this._version;
  set version(String? version) => _$this._version = version;

  DateTime? _grantedAt;
  DateTime? get grantedAt => _$this._grantedAt;
  set grantedAt(DateTime? grantedAt) => _$this._grantedAt = grantedAt;

  DateTime? _withdrawnAt;
  DateTime? get withdrawnAt => _$this._withdrawnAt;
  set withdrawnAt(DateTime? withdrawnAt) => _$this._withdrawnAt = withdrawnAt;

  ConsentBuilder() {
    Consent._defaults(this);
  }

  ConsentBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _kind = $v.kind;
      _granted = $v.granted;
      _version = $v.version;
      _grantedAt = $v.grantedAt;
      _withdrawnAt = $v.withdrawnAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(Consent other) {
    _$v = other as _$Consent;
  }

  @override
  void update(void Function(ConsentBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  Consent build() => _build();

  _$Consent _build() {
    final _$result =
        _$v ??
        _$Consent._(
          kind: BuiltValueNullFieldError.checkNotNull(kind, r'Consent', 'kind'),
          granted: BuiltValueNullFieldError.checkNotNull(granted, r'Consent', 'granted'),
          version: version,
          grantedAt: grantedAt,
          withdrawnAt: withdrawnAt,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
