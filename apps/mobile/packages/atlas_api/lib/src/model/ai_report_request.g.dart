// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_report_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AiReportRequest extends AiReportRequest {
  @override
  final DateTime? analyzedAt;
  @override
  final String id;
  @override
  final AiReportKind kind;
  @override
  final String? note;
  @override
  final AiReportReason reason;

  factory _$AiReportRequest([void Function(AiReportRequestBuilder)? updates]) =>
      (AiReportRequestBuilder()..update(updates))._build();

  _$AiReportRequest._({this.analyzedAt, required this.id, required this.kind, this.note, required this.reason})
    : super._();
  @override
  AiReportRequest rebuild(void Function(AiReportRequestBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  AiReportRequestBuilder toBuilder() => AiReportRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AiReportRequest &&
        analyzedAt == other.analyzedAt &&
        id == other.id &&
        kind == other.kind &&
        note == other.note &&
        reason == other.reason;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, analyzedAt.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, kind.hashCode);
    _$hash = $jc(_$hash, note.hashCode);
    _$hash = $jc(_$hash, reason.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AiReportRequest')
          ..add('analyzedAt', analyzedAt)
          ..add('id', id)
          ..add('kind', kind)
          ..add('note', note)
          ..add('reason', reason))
        .toString();
  }
}

class AiReportRequestBuilder implements Builder<AiReportRequest, AiReportRequestBuilder> {
  _$AiReportRequest? _$v;

  DateTime? _analyzedAt;
  DateTime? get analyzedAt => _$this._analyzedAt;
  set analyzedAt(DateTime? analyzedAt) => _$this._analyzedAt = analyzedAt;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  AiReportKind? _kind;
  AiReportKind? get kind => _$this._kind;
  set kind(AiReportKind? kind) => _$this._kind = kind;

  String? _note;
  String? get note => _$this._note;
  set note(String? note) => _$this._note = note;

  AiReportReason? _reason;
  AiReportReason? get reason => _$this._reason;
  set reason(AiReportReason? reason) => _$this._reason = reason;

  AiReportRequestBuilder() {
    AiReportRequest._defaults(this);
  }

  AiReportRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _analyzedAt = $v.analyzedAt;
      _id = $v.id;
      _kind = $v.kind;
      _note = $v.note;
      _reason = $v.reason;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AiReportRequest other) {
    _$v = other as _$AiReportRequest;
  }

  @override
  void update(void Function(AiReportRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AiReportRequest build() => _build();

  _$AiReportRequest _build() {
    final _$result =
        _$v ??
        _$AiReportRequest._(
          analyzedAt: analyzedAt,
          id: BuiltValueNullFieldError.checkNotNull(id, r'AiReportRequest', 'id'),
          kind: BuiltValueNullFieldError.checkNotNull(kind, r'AiReportRequest', 'kind'),
          note: note,
          reason: BuiltValueNullFieldError.checkNotNull(reason, r'AiReportRequest', 'reason'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
