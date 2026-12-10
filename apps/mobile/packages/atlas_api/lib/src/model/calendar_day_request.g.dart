// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_day_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CalendarDayRequest extends CalendarDayRequest {
  @override
  final String outfitId;
  @override
  final bool worn;

  factory _$CalendarDayRequest([void Function(CalendarDayRequestBuilder)? updates]) =>
      (CalendarDayRequestBuilder()..update(updates))._build();

  _$CalendarDayRequest._({required this.outfitId, required this.worn}) : super._();
  @override
  CalendarDayRequest rebuild(void Function(CalendarDayRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  CalendarDayRequestBuilder toBuilder() => CalendarDayRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CalendarDayRequest && outfitId == other.outfitId && worn == other.worn;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, outfitId.hashCode);
    _$hash = $jc(_$hash, worn.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CalendarDayRequest')
          ..add('outfitId', outfitId)
          ..add('worn', worn))
        .toString();
  }
}

class CalendarDayRequestBuilder implements Builder<CalendarDayRequest, CalendarDayRequestBuilder> {
  _$CalendarDayRequest? _$v;

  String? _outfitId;
  String? get outfitId => _$this._outfitId;
  set outfitId(String? outfitId) => _$this._outfitId = outfitId;

  bool? _worn;
  bool? get worn => _$this._worn;
  set worn(bool? worn) => _$this._worn = worn;

  CalendarDayRequestBuilder() {
    CalendarDayRequest._defaults(this);
  }

  CalendarDayRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _outfitId = $v.outfitId;
      _worn = $v.worn;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CalendarDayRequest other) {
    _$v = other as _$CalendarDayRequest;
  }

  @override
  void update(void Function(CalendarDayRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CalendarDayRequest build() => _build();

  _$CalendarDayRequest _build() {
    final _$result =
        _$v ??
        _$CalendarDayRequest._(
          outfitId: BuiltValueNullFieldError.checkNotNull(outfitId, r'CalendarDayRequest', 'outfitId'),
          worn: BuiltValueNullFieldError.checkNotNull(worn, r'CalendarDayRequest', 'worn'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
