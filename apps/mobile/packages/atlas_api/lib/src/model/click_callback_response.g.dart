// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'click_callback_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ClickCallbackResponse extends ClickCallbackResponse {
  @override
  final int clickTransId;
  @override
  final String merchantTransId;
  @override
  final int? merchantPrepareId;
  @override
  final int? merchantConfirmId;
  @override
  final int error;
  @override
  final String errorNote;

  factory _$ClickCallbackResponse([void Function(ClickCallbackResponseBuilder)? updates]) =>
      (ClickCallbackResponseBuilder()..update(updates))._build();

  _$ClickCallbackResponse._({
    required this.clickTransId,
    required this.merchantTransId,
    this.merchantPrepareId,
    this.merchantConfirmId,
    required this.error,
    required this.errorNote,
  }) : super._();
  @override
  ClickCallbackResponse rebuild(void Function(ClickCallbackResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  ClickCallbackResponseBuilder toBuilder() => ClickCallbackResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ClickCallbackResponse &&
        clickTransId == other.clickTransId &&
        merchantTransId == other.merchantTransId &&
        merchantPrepareId == other.merchantPrepareId &&
        merchantConfirmId == other.merchantConfirmId &&
        error == other.error &&
        errorNote == other.errorNote;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, clickTransId.hashCode);
    _$hash = $jc(_$hash, merchantTransId.hashCode);
    _$hash = $jc(_$hash, merchantPrepareId.hashCode);
    _$hash = $jc(_$hash, merchantConfirmId.hashCode);
    _$hash = $jc(_$hash, error.hashCode);
    _$hash = $jc(_$hash, errorNote.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ClickCallbackResponse')
          ..add('clickTransId', clickTransId)
          ..add('merchantTransId', merchantTransId)
          ..add('merchantPrepareId', merchantPrepareId)
          ..add('merchantConfirmId', merchantConfirmId)
          ..add('error', error)
          ..add('errorNote', errorNote))
        .toString();
  }
}

class ClickCallbackResponseBuilder implements Builder<ClickCallbackResponse, ClickCallbackResponseBuilder> {
  _$ClickCallbackResponse? _$v;

  int? _clickTransId;
  int? get clickTransId => _$this._clickTransId;
  set clickTransId(int? clickTransId) => _$this._clickTransId = clickTransId;

  String? _merchantTransId;
  String? get merchantTransId => _$this._merchantTransId;
  set merchantTransId(String? merchantTransId) => _$this._merchantTransId = merchantTransId;

  int? _merchantPrepareId;
  int? get merchantPrepareId => _$this._merchantPrepareId;
  set merchantPrepareId(int? merchantPrepareId) => _$this._merchantPrepareId = merchantPrepareId;

  int? _merchantConfirmId;
  int? get merchantConfirmId => _$this._merchantConfirmId;
  set merchantConfirmId(int? merchantConfirmId) => _$this._merchantConfirmId = merchantConfirmId;

  int? _error;
  int? get error => _$this._error;
  set error(int? error) => _$this._error = error;

  String? _errorNote;
  String? get errorNote => _$this._errorNote;
  set errorNote(String? errorNote) => _$this._errorNote = errorNote;

  ClickCallbackResponseBuilder() {
    ClickCallbackResponse._defaults(this);
  }

  ClickCallbackResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _clickTransId = $v.clickTransId;
      _merchantTransId = $v.merchantTransId;
      _merchantPrepareId = $v.merchantPrepareId;
      _merchantConfirmId = $v.merchantConfirmId;
      _error = $v.error;
      _errorNote = $v.errorNote;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ClickCallbackResponse other) {
    _$v = other as _$ClickCallbackResponse;
  }

  @override
  void update(void Function(ClickCallbackResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ClickCallbackResponse build() => _build();

  _$ClickCallbackResponse _build() {
    final _$result =
        _$v ??
        _$ClickCallbackResponse._(
          clickTransId: BuiltValueNullFieldError.checkNotNull(clickTransId, r'ClickCallbackResponse', 'clickTransId'),
          merchantTransId: BuiltValueNullFieldError.checkNotNull(
            merchantTransId,
            r'ClickCallbackResponse',
            'merchantTransId',
          ),
          merchantPrepareId: merchantPrepareId,
          merchantConfirmId: merchantConfirmId,
          error: BuiltValueNullFieldError.checkNotNull(error, r'ClickCallbackResponse', 'error'),
          errorNote: BuiltValueNullFieldError.checkNotNull(errorNote, r'ClickCallbackResponse', 'errorNote'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
