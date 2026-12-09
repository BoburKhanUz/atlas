// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$WardrobeStatsResponse extends WardrobeStatsResponse {
  @override
  final WardrobeStats stats;

  factory _$WardrobeStatsResponse([void Function(WardrobeStatsResponseBuilder)? updates]) =>
      (WardrobeStatsResponseBuilder()..update(updates))._build();

  _$WardrobeStatsResponse._({required this.stats}) : super._();
  @override
  WardrobeStatsResponse rebuild(void Function(WardrobeStatsResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsResponseBuilder toBuilder() => WardrobeStatsResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsResponse && stats == other.stats;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, stats.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsResponse')..add('stats', stats)).toString();
  }
}

class WardrobeStatsResponseBuilder implements Builder<WardrobeStatsResponse, WardrobeStatsResponseBuilder> {
  _$WardrobeStatsResponse? _$v;

  WardrobeStatsBuilder? _stats;
  WardrobeStatsBuilder get stats => _$this._stats ??= WardrobeStatsBuilder();
  set stats(WardrobeStatsBuilder? stats) => _$this._stats = stats;

  WardrobeStatsResponseBuilder() {
    WardrobeStatsResponse._defaults(this);
  }

  WardrobeStatsResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _stats = $v.stats.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsResponse other) {
    _$v = other as _$WardrobeStatsResponse;
  }

  @override
  void update(void Function(WardrobeStatsResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsResponse build() => _build();

  _$WardrobeStatsResponse _build() {
    _$WardrobeStatsResponse _$result;
    try {
      _$result = _$v ?? _$WardrobeStatsResponse._(stats: stats.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'stats';
        stats.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeStatsResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
