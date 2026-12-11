// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_upload_list_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$WardrobeUploadListResponse extends WardrobeUploadListResponse {
  @override
  final bool hasMore;
  @override
  final BuiltList<WardrobeUpload> uploads;

  factory _$WardrobeUploadListResponse([void Function(WardrobeUploadListResponseBuilder)? updates]) =>
      (WardrobeUploadListResponseBuilder()..update(updates))._build();

  _$WardrobeUploadListResponse._({required this.hasMore, required this.uploads}) : super._();
  @override
  WardrobeUploadListResponse rebuild(void Function(WardrobeUploadListResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeUploadListResponseBuilder toBuilder() => WardrobeUploadListResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeUploadListResponse && hasMore == other.hasMore && uploads == other.uploads;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, hasMore.hashCode);
    _$hash = $jc(_$hash, uploads.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeUploadListResponse')
          ..add('hasMore', hasMore)
          ..add('uploads', uploads))
        .toString();
  }
}

class WardrobeUploadListResponseBuilder
    implements Builder<WardrobeUploadListResponse, WardrobeUploadListResponseBuilder> {
  _$WardrobeUploadListResponse? _$v;

  bool? _hasMore;
  bool? get hasMore => _$this._hasMore;
  set hasMore(bool? hasMore) => _$this._hasMore = hasMore;

  ListBuilder<WardrobeUpload>? _uploads;
  ListBuilder<WardrobeUpload> get uploads => _$this._uploads ??= ListBuilder<WardrobeUpload>();
  set uploads(ListBuilder<WardrobeUpload>? uploads) => _$this._uploads = uploads;

  WardrobeUploadListResponseBuilder() {
    WardrobeUploadListResponse._defaults(this);
  }

  WardrobeUploadListResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _hasMore = $v.hasMore;
      _uploads = $v.uploads.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeUploadListResponse other) {
    _$v = other as _$WardrobeUploadListResponse;
  }

  @override
  void update(void Function(WardrobeUploadListResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeUploadListResponse build() => _build();

  _$WardrobeUploadListResponse _build() {
    _$WardrobeUploadListResponse _$result;
    try {
      _$result =
          _$v ??
          _$WardrobeUploadListResponse._(
            hasMore: BuiltValueNullFieldError.checkNotNull(hasMore, r'WardrobeUploadListResponse', 'hasMore'),
            uploads: uploads.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'uploads';
        uploads.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeUploadListResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
