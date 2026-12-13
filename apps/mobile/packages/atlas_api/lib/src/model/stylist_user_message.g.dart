// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stylist_user_message.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$StylistUserMessage extends StylistUserMessage {
  @override
  final String id;
  @override
  final String content;
  @override
  final DateTime createdAt;
  @override
  final StylistReplyState replyState;

  factory _$StylistUserMessage([void Function(StylistUserMessageBuilder)? updates]) =>
      (StylistUserMessageBuilder()..update(updates))._build();

  _$StylistUserMessage._({required this.id, required this.content, required this.createdAt, required this.replyState})
    : super._();
  @override
  StylistUserMessage rebuild(void Function(StylistUserMessageBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  StylistUserMessageBuilder toBuilder() => StylistUserMessageBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StylistUserMessage &&
        id == other.id &&
        content == other.content &&
        createdAt == other.createdAt &&
        replyState == other.replyState;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, content.hashCode);
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, replyState.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StylistUserMessage')
          ..add('id', id)
          ..add('content', content)
          ..add('createdAt', createdAt)
          ..add('replyState', replyState))
        .toString();
  }
}

class StylistUserMessageBuilder implements Builder<StylistUserMessage, StylistUserMessageBuilder> {
  _$StylistUserMessage? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _content;
  String? get content => _$this._content;
  set content(String? content) => _$this._content = content;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  StylistReplyState? _replyState;
  StylistReplyState? get replyState => _$this._replyState;
  set replyState(StylistReplyState? replyState) => _$this._replyState = replyState;

  StylistUserMessageBuilder() {
    StylistUserMessage._defaults(this);
  }

  StylistUserMessageBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _content = $v.content;
      _createdAt = $v.createdAt;
      _replyState = $v.replyState;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StylistUserMessage other) {
    _$v = other as _$StylistUserMessage;
  }

  @override
  void update(void Function(StylistUserMessageBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StylistUserMessage build() => _build();

  _$StylistUserMessage _build() {
    final _$result =
        _$v ??
        _$StylistUserMessage._(
          id: BuiltValueNullFieldError.checkNotNull(id, r'StylistUserMessage', 'id'),
          content: BuiltValueNullFieldError.checkNotNull(content, r'StylistUserMessage', 'content'),
          createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'StylistUserMessage', 'createdAt'),
          replyState: BuiltValueNullFieldError.checkNotNull(replyState, r'StylistUserMessage', 'replyState'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
