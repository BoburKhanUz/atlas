// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stylist_conversation_message.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const StylistConversationMessageReplyStateEnum _$stylistConversationMessageReplyStateEnum_answering =
    const StylistConversationMessageReplyStateEnum._('answering');
const StylistConversationMessageReplyStateEnum _$stylistConversationMessageReplyStateEnum_answered =
    const StylistConversationMessageReplyStateEnum._('answered');
const StylistConversationMessageReplyStateEnum _$stylistConversationMessageReplyStateEnum_failed =
    const StylistConversationMessageReplyStateEnum._('failed');
const StylistConversationMessageReplyStateEnum _$stylistConversationMessageReplyStateEnum_unknownDefaultOpenApi =
    const StylistConversationMessageReplyStateEnum._('unknownDefaultOpenApi');

StylistConversationMessageReplyStateEnum _$stylistConversationMessageReplyStateEnumValueOf(String name) {
  switch (name) {
    case 'answering':
      return _$stylistConversationMessageReplyStateEnum_answering;
    case 'answered':
      return _$stylistConversationMessageReplyStateEnum_answered;
    case 'failed':
      return _$stylistConversationMessageReplyStateEnum_failed;
    case 'unknownDefaultOpenApi':
      return _$stylistConversationMessageReplyStateEnum_unknownDefaultOpenApi;
    default:
      return _$stylistConversationMessageReplyStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<StylistConversationMessageReplyStateEnum> _$stylistConversationMessageReplyStateEnumValues =
    BuiltSet<StylistConversationMessageReplyStateEnum>(const <StylistConversationMessageReplyStateEnum>[
      _$stylistConversationMessageReplyStateEnum_answering,
      _$stylistConversationMessageReplyStateEnum_answered,
      _$stylistConversationMessageReplyStateEnum_failed,
      _$stylistConversationMessageReplyStateEnum_unknownDefaultOpenApi,
    ]);

Serializer<StylistConversationMessageReplyStateEnum> _$stylistConversationMessageReplyStateEnumSerializer =
    _$StylistConversationMessageReplyStateEnumSerializer();

class _$StylistConversationMessageReplyStateEnumSerializer
    implements PrimitiveSerializer<StylistConversationMessageReplyStateEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'answering': 'answering',
    'answered': 'answered',
    'failed': 'failed',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'answering': 'answering',
    'answered': 'answered',
    'failed': 'failed',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[StylistConversationMessageReplyStateEnum];
  @override
  final String wireName = 'StylistConversationMessageReplyStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    StylistConversationMessageReplyStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  StylistConversationMessageReplyStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => StylistConversationMessageReplyStateEnum.valueOf(
    _fromWire[serialized] ?? (serialized is String ? serialized : ''),
  );
}

class _$StylistConversationMessage extends StylistConversationMessage {
  @override
  final String content;
  @override
  final DateTime createdAt;
  @override
  final String id;
  @override
  final BuiltList<StylistItem> items;
  @override
  final StylistOutfit outfit;
  @override
  final String role;
  @override
  final StylistConversationMessageReplyStateEnum? replyState;
  @override
  final bool reported;

  factory _$StylistConversationMessage([void Function(StylistConversationMessageBuilder)? updates]) =>
      (StylistConversationMessageBuilder()..update(updates))._build();

  _$StylistConversationMessage._({
    required this.content,
    required this.createdAt,
    required this.id,
    required this.items,
    required this.outfit,
    required this.role,
    this.replyState,
    required this.reported,
  }) : super._();
  @override
  StylistConversationMessage rebuild(void Function(StylistConversationMessageBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  StylistConversationMessageBuilder toBuilder() => StylistConversationMessageBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StylistConversationMessage &&
        content == other.content &&
        createdAt == other.createdAt &&
        id == other.id &&
        items == other.items &&
        outfit == other.outfit &&
        role == other.role &&
        replyState == other.replyState &&
        reported == other.reported;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, content.hashCode);
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, items.hashCode);
    _$hash = $jc(_$hash, outfit.hashCode);
    _$hash = $jc(_$hash, role.hashCode);
    _$hash = $jc(_$hash, replyState.hashCode);
    _$hash = $jc(_$hash, reported.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StylistConversationMessage')
          ..add('content', content)
          ..add('createdAt', createdAt)
          ..add('id', id)
          ..add('items', items)
          ..add('outfit', outfit)
          ..add('role', role)
          ..add('replyState', replyState)
          ..add('reported', reported))
        .toString();
  }
}

class StylistConversationMessageBuilder
    implements Builder<StylistConversationMessage, StylistConversationMessageBuilder> {
  _$StylistConversationMessage? _$v;

  String? _content;
  String? get content => _$this._content;
  set content(String? content) => _$this._content = content;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  ListBuilder<StylistItem>? _items;
  ListBuilder<StylistItem> get items => _$this._items ??= ListBuilder<StylistItem>();
  set items(ListBuilder<StylistItem>? items) => _$this._items = items;

  StylistOutfitBuilder? _outfit;
  StylistOutfitBuilder get outfit => _$this._outfit ??= StylistOutfitBuilder();
  set outfit(StylistOutfitBuilder? outfit) => _$this._outfit = outfit;

  String? _role;
  String? get role => _$this._role;
  set role(String? role) => _$this._role = role;

  StylistConversationMessageReplyStateEnum? _replyState;
  StylistConversationMessageReplyStateEnum? get replyState => _$this._replyState;
  set replyState(StylistConversationMessageReplyStateEnum? replyState) => _$this._replyState = replyState;

  bool? _reported;
  bool? get reported => _$this._reported;
  set reported(bool? reported) => _$this._reported = reported;

  StylistConversationMessageBuilder() {
    StylistConversationMessage._defaults(this);
  }

  StylistConversationMessageBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _content = $v.content;
      _createdAt = $v.createdAt;
      _id = $v.id;
      _items = $v.items.toBuilder();
      _outfit = $v.outfit.toBuilder();
      _role = $v.role;
      _replyState = $v.replyState;
      _reported = $v.reported;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StylistConversationMessage other) {
    _$v = other as _$StylistConversationMessage;
  }

  @override
  void update(void Function(StylistConversationMessageBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StylistConversationMessage build() => _build();

  _$StylistConversationMessage _build() {
    _$StylistConversationMessage _$result;
    try {
      _$result =
          _$v ??
          _$StylistConversationMessage._(
            content: BuiltValueNullFieldError.checkNotNull(content, r'StylistConversationMessage', 'content'),
            createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'StylistConversationMessage', 'createdAt'),
            id: BuiltValueNullFieldError.checkNotNull(id, r'StylistConversationMessage', 'id'),
            items: items.build(),
            outfit: outfit.build(),
            role: BuiltValueNullFieldError.checkNotNull(role, r'StylistConversationMessage', 'role'),
            replyState: replyState,
            reported: BuiltValueNullFieldError.checkNotNull(reported, r'StylistConversationMessage', 'reported'),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'items';
        items.build();
        _$failedField = 'outfit';
        outfit.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'StylistConversationMessage', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
