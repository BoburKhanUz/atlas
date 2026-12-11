// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_upload_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$WardrobeUploadResponse extends WardrobeUploadResponse {
  @override
  final WardrobeUpload upload;

  factory _$WardrobeUploadResponse([void Function(WardrobeUploadResponseBuilder)? updates]) =>
      (WardrobeUploadResponseBuilder()..update(updates))._build();

  _$WardrobeUploadResponse._({required this.upload}) : super._();
  @override
  WardrobeUploadResponse rebuild(void Function(WardrobeUploadResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeUploadResponseBuilder toBuilder() => WardrobeUploadResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeUploadResponse && upload == other.upload;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, upload.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeUploadResponse')..add('upload', upload)).toString();
  }
}

class WardrobeUploadResponseBuilder implements Builder<WardrobeUploadResponse, WardrobeUploadResponseBuilder> {
  _$WardrobeUploadResponse? _$v;

  WardrobeUploadBuilder? _upload;
  WardrobeUploadBuilder get upload => _$this._upload ??= WardrobeUploadBuilder();
  set upload(WardrobeUploadBuilder? upload) => _$this._upload = upload;

  WardrobeUploadResponseBuilder() {
    WardrobeUploadResponse._defaults(this);
  }

  WardrobeUploadResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _upload = $v.upload.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeUploadResponse other) {
    _$v = other as _$WardrobeUploadResponse;
  }

  @override
  void update(void Function(WardrobeUploadResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeUploadResponse build() => _build();

  _$WardrobeUploadResponse _build() {
    _$WardrobeUploadResponse _$result;
    try {
      _$result = _$v ?? _$WardrobeUploadResponse._(upload: upload.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'upload';
        upload.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeUploadResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
