// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_report_reason.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const AiReportReason _$offensive = const AiReportReason._('offensive');
const AiReportReason _$dangerous = const AiReportReason._('dangerous');
const AiReportReason _$wrong = const AiReportReason._('wrong');
const AiReportReason _$other = const AiReportReason._('other');
const AiReportReason _$unknownDefaultOpenApi = const AiReportReason._('unknownDefaultOpenApi');

AiReportReason _$valueOf(String name) {
  switch (name) {
    case 'offensive':
      return _$offensive;
    case 'dangerous':
      return _$dangerous;
    case 'wrong':
      return _$wrong;
    case 'other':
      return _$other;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<AiReportReason> _$values = BuiltSet<AiReportReason>(const <AiReportReason>[
  _$offensive,
  _$dangerous,
  _$wrong,
  _$other,
  _$unknownDefaultOpenApi,
]);

class _$AiReportReasonMeta {
  const _$AiReportReasonMeta();
  AiReportReason get offensive => _$offensive;
  AiReportReason get dangerous => _$dangerous;
  AiReportReason get wrong => _$wrong;
  AiReportReason get other => _$other;
  AiReportReason get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  AiReportReason valueOf(String name) => _$valueOf(name);
  BuiltSet<AiReportReason> get values => _$values;
}

abstract class _$AiReportReasonMixin {
  // ignore: non_constant_identifier_names
  _$AiReportReasonMeta get AiReportReason => const _$AiReportReasonMeta();
}

Serializer<AiReportReason> _$aiReportReasonSerializer = _$AiReportReasonSerializer();

class _$AiReportReasonSerializer implements PrimitiveSerializer<AiReportReason> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'offensive': 'offensive',
    'dangerous': 'dangerous',
    'wrong': 'wrong',
    'other': 'other',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'offensive': 'offensive',
    'dangerous': 'dangerous',
    'wrong': 'wrong',
    'other': 'other',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[AiReportReason];
  @override
  final String wireName = 'AiReportReason';

  @override
  Object serialize(Serializers serializers, AiReportReason object, {FullType specifiedType = FullType.unspecified}) =>
      _toWire[object.name] ?? object.name;

  @override
  AiReportReason deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => AiReportReason.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
