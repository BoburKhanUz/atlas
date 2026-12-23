// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_report.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AiReport extends AiReport {
  @override
  final DateTime createdAt;
  @override
  final String id;
  @override
  final AiReportKind kind;
  @override
  final AiReportReason reason;

  factory _$AiReport([void Function(AiReportBuilder)? updates]) => (AiReportBuilder()..update(updates))._build();

  _$AiReport._({required this.createdAt, required this.id, required this.kind, required this.reason}) : super._();
  @override
  AiReport rebuild(void Function(AiReportBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  AiReportBuilder toBuilder() => AiReportBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AiReport &&
        createdAt == other.createdAt &&
        id == other.id &&
        kind == other.kind &&
        reason == other.reason;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, kind.hashCode);
    _$hash = $jc(_$hash, reason.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AiReport')
          ..add('createdAt', createdAt)
          ..add('id', id)
          ..add('kind', kind)
          ..add('reason', reason))
        .toString();
  }
}

class AiReportBuilder implements Builder<AiReport, AiReportBuilder> {
  _$AiReport? _$v;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  AiReportKind? _kind;
  AiReportKind? get kind => _$this._kind;
  set kind(AiReportKind? kind) => _$this._kind = kind;

  AiReportReason? _reason;
  AiReportReason? get reason => _$this._reason;
  set reason(AiReportReason? reason) => _$this._reason = reason;

  AiReportBuilder() {
    AiReport._defaults(this);
  }

  AiReportBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _createdAt = $v.createdAt;
      _id = $v.id;
      _kind = $v.kind;
      _reason = $v.reason;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AiReport other) {
    _$v = other as _$AiReport;
  }

  @override
  void update(void Function(AiReportBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AiReport build() => _build();

  _$AiReport _build() {
    final _$result =
        _$v ??
        _$AiReport._(
          createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'AiReport', 'createdAt'),
          id: BuiltValueNullFieldError.checkNotNull(id, r'AiReport', 'id'),
          kind: BuiltValueNullFieldError.checkNotNull(kind, r'AiReport', 'kind'),
          reason: BuiltValueNullFieldError.checkNotNull(reason, r'AiReport', 'reason'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
