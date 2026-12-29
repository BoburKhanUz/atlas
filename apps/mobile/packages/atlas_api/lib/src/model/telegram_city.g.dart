// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_city.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const TelegramCity _$tashkent = const TelegramCity._('tashkent');
const TelegramCity _$samarkand = const TelegramCity._('samarkand');
const TelegramCity _$bukhara = const TelegramCity._('bukhara');
const TelegramCity _$andijan = const TelegramCity._('andijan');
const TelegramCity _$namangan = const TelegramCity._('namangan');
const TelegramCity _$fergana = const TelegramCity._('fergana');
const TelegramCity _$nukus = const TelegramCity._('nukus');
const TelegramCity _$karshi = const TelegramCity._('karshi');
const TelegramCity _$termez = const TelegramCity._('termez');
const TelegramCity _$jizzakh = const TelegramCity._('jizzakh');
const TelegramCity _$gulistan = const TelegramCity._('gulistan');
const TelegramCity _$navoi = const TelegramCity._('navoi');
const TelegramCity _$urgench = const TelegramCity._('urgench');
const TelegramCity _$unknownDefaultOpenApi = const TelegramCity._('unknownDefaultOpenApi');

TelegramCity _$valueOf(String name) {
  switch (name) {
    case 'tashkent':
      return _$tashkent;
    case 'samarkand':
      return _$samarkand;
    case 'bukhara':
      return _$bukhara;
    case 'andijan':
      return _$andijan;
    case 'namangan':
      return _$namangan;
    case 'fergana':
      return _$fergana;
    case 'nukus':
      return _$nukus;
    case 'karshi':
      return _$karshi;
    case 'termez':
      return _$termez;
    case 'jizzakh':
      return _$jizzakh;
    case 'gulistan':
      return _$gulistan;
    case 'navoi':
      return _$navoi;
    case 'urgench':
      return _$urgench;
    case 'unknownDefaultOpenApi':
      return _$unknownDefaultOpenApi;
    default:
      return _$unknownDefaultOpenApi;
  }
}

final BuiltSet<TelegramCity> _$values = BuiltSet<TelegramCity>(const <TelegramCity>[
  _$tashkent,
  _$samarkand,
  _$bukhara,
  _$andijan,
  _$namangan,
  _$fergana,
  _$nukus,
  _$karshi,
  _$termez,
  _$jizzakh,
  _$gulistan,
  _$navoi,
  _$urgench,
  _$unknownDefaultOpenApi,
]);

class _$TelegramCityMeta {
  const _$TelegramCityMeta();
  TelegramCity get tashkent => _$tashkent;
  TelegramCity get samarkand => _$samarkand;
  TelegramCity get bukhara => _$bukhara;
  TelegramCity get andijan => _$andijan;
  TelegramCity get namangan => _$namangan;
  TelegramCity get fergana => _$fergana;
  TelegramCity get nukus => _$nukus;
  TelegramCity get karshi => _$karshi;
  TelegramCity get termez => _$termez;
  TelegramCity get jizzakh => _$jizzakh;
  TelegramCity get gulistan => _$gulistan;
  TelegramCity get navoi => _$navoi;
  TelegramCity get urgench => _$urgench;
  TelegramCity get unknownDefaultOpenApi => _$unknownDefaultOpenApi;
  TelegramCity valueOf(String name) => _$valueOf(name);
  BuiltSet<TelegramCity> get values => _$values;
}

abstract class _$TelegramCityMixin {
  // ignore: non_constant_identifier_names
  _$TelegramCityMeta get TelegramCity => const _$TelegramCityMeta();
}

Serializer<TelegramCity> _$telegramCitySerializer = _$TelegramCitySerializer();

class _$TelegramCitySerializer implements PrimitiveSerializer<TelegramCity> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'tashkent': 'tashkent',
    'samarkand': 'samarkand',
    'bukhara': 'bukhara',
    'andijan': 'andijan',
    'namangan': 'namangan',
    'fergana': 'fergana',
    'nukus': 'nukus',
    'karshi': 'karshi',
    'termez': 'termez',
    'jizzakh': 'jizzakh',
    'gulistan': 'gulistan',
    'navoi': 'navoi',
    'urgench': 'urgench',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'tashkent': 'tashkent',
    'samarkand': 'samarkand',
    'bukhara': 'bukhara',
    'andijan': 'andijan',
    'namangan': 'namangan',
    'fergana': 'fergana',
    'nukus': 'nukus',
    'karshi': 'karshi',
    'termez': 'termez',
    'jizzakh': 'jizzakh',
    'gulistan': 'gulistan',
    'navoi': 'navoi',
    'urgench': 'urgench',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[TelegramCity];
  @override
  final String wireName = 'TelegramCity';

  @override
  Object serialize(Serializers serializers, TelegramCity object, {FullType specifiedType = FullType.unspecified}) =>
      _toWire[object.name] ?? object.name;

  @override
  TelegramCity deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => TelegramCity.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
