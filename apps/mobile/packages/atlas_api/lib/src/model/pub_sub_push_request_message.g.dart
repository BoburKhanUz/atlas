// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pub_sub_push_request_message.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PubSubPushRequestMessage extends PubSubPushRequestMessage {
  @override
  final String data;
  @override
  final String? messageId;
  @override
  final String? publishTime;
  @override
  final JsonObject? attributes;

  factory _$PubSubPushRequestMessage([void Function(PubSubPushRequestMessageBuilder)? updates]) =>
      (PubSubPushRequestMessageBuilder()..update(updates))._build();

  _$PubSubPushRequestMessage._({required this.data, this.messageId, this.publishTime, this.attributes}) : super._();
  @override
  PubSubPushRequestMessage rebuild(void Function(PubSubPushRequestMessageBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PubSubPushRequestMessageBuilder toBuilder() => PubSubPushRequestMessageBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PubSubPushRequestMessage &&
        data == other.data &&
        messageId == other.messageId &&
        publishTime == other.publishTime &&
        attributes == other.attributes;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, data.hashCode);
    _$hash = $jc(_$hash, messageId.hashCode);
    _$hash = $jc(_$hash, publishTime.hashCode);
    _$hash = $jc(_$hash, attributes.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PubSubPushRequestMessage')
          ..add('data', data)
          ..add('messageId', messageId)
          ..add('publishTime', publishTime)
          ..add('attributes', attributes))
        .toString();
  }
}

class PubSubPushRequestMessageBuilder implements Builder<PubSubPushRequestMessage, PubSubPushRequestMessageBuilder> {
  _$PubSubPushRequestMessage? _$v;

  String? _data;
  String? get data => _$this._data;
  set data(String? data) => _$this._data = data;

  String? _messageId;
  String? get messageId => _$this._messageId;
  set messageId(String? messageId) => _$this._messageId = messageId;

  String? _publishTime;
  String? get publishTime => _$this._publishTime;
  set publishTime(String? publishTime) => _$this._publishTime = publishTime;

  JsonObject? _attributes;
  JsonObject? get attributes => _$this._attributes;
  set attributes(JsonObject? attributes) => _$this._attributes = attributes;

  PubSubPushRequestMessageBuilder() {
    PubSubPushRequestMessage._defaults(this);
  }

  PubSubPushRequestMessageBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _data = $v.data;
      _messageId = $v.messageId;
      _publishTime = $v.publishTime;
      _attributes = $v.attributes;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PubSubPushRequestMessage other) {
    _$v = other as _$PubSubPushRequestMessage;
  }

  @override
  void update(void Function(PubSubPushRequestMessageBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PubSubPushRequestMessage build() => _build();

  _$PubSubPushRequestMessage _build() {
    final _$result =
        _$v ??
        _$PubSubPushRequestMessage._(
          data: BuiltValueNullFieldError.checkNotNull(data, r'PubSubPushRequestMessage', 'data'),
          messageId: messageId,
          publishTime: publishTime,
          attributes: attributes,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
