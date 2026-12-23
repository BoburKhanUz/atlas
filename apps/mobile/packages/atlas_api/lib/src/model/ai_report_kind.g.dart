// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_report_kind.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const AiReportKind _$stylistAnswer = const AiReportKind._('stylistAnswer');
const AiReportKind _$outfitChoice = const AiReportKind._('outfitChoice');
const AiReportKind _$savedOutfit = const AiReportKind._('savedOutfit');
const AiReportKind _$colorProfile = const AiReportKind._('colorProfile');
const AiReportKind _$unknownDefaultOpenApi = const AiReportKind._('unknownDefaultOpenApi');

AiReportKind _$valueOf(String name) {
  switch (name) {
    case 'stylistAnswer':
      return _$stylistAnswer;
    case 'outfitChoice':
      return _$outfitChoice;
    case 'savedOutfit':
      return _$savedOutfit;
    case 'colorProfile':
      return _$colorProfile;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<AiReportKind> _$values = BuiltSet<AiReportKind>(const <AiReportKind>[
  _$stylistAnswer,
  _$outfitChoice,
  _$savedOutfit,
  _$colorProfile,
  _$unknownDefaultOpenApi,
]);

class _$AiReportKindMeta {
  const _$AiReportKindMeta();
  AiReportKind get stylistAnswer => _$stylistAnswer;
  AiReportKind get outfitChoice => _$outfitChoice;
  AiReportKind get savedOutfit => _$savedOutfit;
  AiReportKind get colorProfile => _$colorProfile;
  AiReportKind get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  AiReportKind valueOf(String name) => _$valueOf(name);
  BuiltSet<AiReportKind> get values => _$values;
}

abstract class _$AiReportKindMixin {
  // ignore: non_constant_identifier_names
  _$AiReportKindMeta get AiReportKind => const _$AiReportKindMeta();
}

Serializer<AiReportKind> _$aiReportKindSerializer = _$AiReportKindSerializer();

class _$AiReportKindSerializer implements PrimitiveSerializer<AiReportKind> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'stylistAnswer': 'stylist_answer',
    'outfitChoice': 'outfit_choice',
    'savedOutfit': 'saved_outfit',
    'colorProfile': 'color_profile',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'stylist_answer': 'stylistAnswer',
    'outfit_choice': 'outfitChoice',
    'saved_outfit': 'savedOutfit',
    'color_profile': 'colorProfile',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[AiReportKind];
  @override
  final String wireName = 'AiReportKind';

  @override
  Object serialize(Serializers serializers, AiReportKind object, {FullType specifiedType = FullType.unspecified}) =>
      _toWire[object.name] ?? object.name;

  @override
  AiReportKind deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => AiReportKind.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
