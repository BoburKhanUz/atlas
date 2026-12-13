// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stylist_reply_state.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const StylistReplyState _$answering = const StylistReplyState._('answering');
const StylistReplyState _$answered = const StylistReplyState._('answered');
const StylistReplyState _$failed = const StylistReplyState._('failed');
const StylistReplyState _$unknownDefaultOpenApi = const StylistReplyState._('unknownDefaultOpenApi');

StylistReplyState _$valueOf(String name) {
  switch (name) {
    case 'answering':
      return _$answering;
    case 'answered':
      return _$answered;
    case 'failed':
      return _$failed;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<StylistReplyState> _$values = BuiltSet<StylistReplyState>(const <StylistReplyState>[
  _$answering,
  _$answered,
  _$failed,
  _$unknownDefaultOpenApi,
]);

class _$StylistReplyStateMeta {
  const _$StylistReplyStateMeta();
  StylistReplyState get answering => _$answering;
  StylistReplyState get answered => _$answered;
  StylistReplyState get failed => _$failed;
  StylistReplyState get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  StylistReplyState valueOf(String name) => _$valueOf(name);
  BuiltSet<StylistReplyState> get values => _$values;
}

abstract class _$StylistReplyStateMixin {
  // ignore: non_constant_identifier_names
  _$StylistReplyStateMeta get StylistReplyState => const _$StylistReplyStateMeta();
}

Serializer<StylistReplyState> _$stylistReplyStateSerializer = _$StylistReplyStateSerializer();

class _$StylistReplyStateSerializer implements PrimitiveSerializer<StylistReplyState> {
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
  final Iterable<Type> types = const <Type>[StylistReplyState];
  @override
  final String wireName = 'StylistReplyState';

  @override
  Object serialize(
    Serializers serializers,
    StylistReplyState object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  StylistReplyState deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => StylistReplyState.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
