// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stylist_message_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$StylistMessageResponse extends StylistMessageResponse {
  @override
  final String conversationId;
  @override
  final StylistUserMessage message;

  factory _$StylistMessageResponse([void Function(StylistMessageResponseBuilder)? updates]) =>
      (StylistMessageResponseBuilder()..update(updates))._build();

  _$StylistMessageResponse._({required this.conversationId, required this.message}) : super._();
  @override
  StylistMessageResponse rebuild(void Function(StylistMessageResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  StylistMessageResponseBuilder toBuilder() => StylistMessageResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StylistMessageResponse && conversationId == other.conversationId && message == other.message;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, conversationId.hashCode);
    _$hash = $jc(_$hash, message.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StylistMessageResponse')
          ..add('conversationId', conversationId)
          ..add('message', message))
        .toString();
  }
}

class StylistMessageResponseBuilder implements Builder<StylistMessageResponse, StylistMessageResponseBuilder> {
  _$StylistMessageResponse? _$v;

  String? _conversationId;
  String? get conversationId => _$this._conversationId;
  set conversationId(String? conversationId) => _$this._conversationId = conversationId;

  StylistUserMessageBuilder? _message;
  StylistUserMessageBuilder get message => _$this._message ??= StylistUserMessageBuilder();
  set message(StylistUserMessageBuilder? message) => _$this._message = message;

  StylistMessageResponseBuilder() {
    StylistMessageResponse._defaults(this);
  }

  StylistMessageResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _conversationId = $v.conversationId;
      _message = $v.message.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StylistMessageResponse other) {
    _$v = other as _$StylistMessageResponse;
  }

  @override
  void update(void Function(StylistMessageResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StylistMessageResponse build() => _build();

  _$StylistMessageResponse _build() {
    _$StylistMessageResponse _$result;
    try {
      _$result =
          _$v ??
          _$StylistMessageResponse._(
            conversationId: BuiltValueNullFieldError.checkNotNull(
              conversationId,
              r'StylistMessageResponse',
              'conversationId',
            ),
            message: message.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'message';
        message.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'StylistMessageResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
