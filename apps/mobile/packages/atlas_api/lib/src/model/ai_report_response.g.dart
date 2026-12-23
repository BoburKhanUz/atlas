// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_report_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AiReportResponse extends AiReportResponse {
  @override
  final AiReport report;

  factory _$AiReportResponse([void Function(AiReportResponseBuilder)? updates]) =>
      (AiReportResponseBuilder()..update(updates))._build();

  _$AiReportResponse._({required this.report}) : super._();
  @override
  AiReportResponse rebuild(void Function(AiReportResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  AiReportResponseBuilder toBuilder() => AiReportResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AiReportResponse && report == other.report;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, report.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AiReportResponse')..add('report', report)).toString();
  }
}

class AiReportResponseBuilder implements Builder<AiReportResponse, AiReportResponseBuilder> {
  _$AiReportResponse? _$v;

  AiReportBuilder? _report;
  AiReportBuilder get report => _$this._report ??= AiReportBuilder();
  set report(AiReportBuilder? report) => _$this._report = report;

  AiReportResponseBuilder() {
    AiReportResponse._defaults(this);
  }

  AiReportResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _report = $v.report.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AiReportResponse other) {
    _$v = other as _$AiReportResponse;
  }

  @override
  void update(void Function(AiReportResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AiReportResponse build() => _build();

  _$AiReportResponse _build() {
    _$AiReportResponse _$result;
    try {
      _$result = _$v ?? _$AiReportResponse._(report: report.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'report';
        report.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'AiReportResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
