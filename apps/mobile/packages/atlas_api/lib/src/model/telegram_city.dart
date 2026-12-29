//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'telegram_city.g.dart';

class TelegramCity extends EnumClass {
  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'tashkent')
  static const TelegramCity tashkent = _$tashkent;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'samarkand')
  static const TelegramCity samarkand = _$samarkand;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'bukhara')
  static const TelegramCity bukhara = _$bukhara;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'andijan')
  static const TelegramCity andijan = _$andijan;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'namangan')
  static const TelegramCity namangan = _$namangan;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'fergana')
  static const TelegramCity fergana = _$fergana;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'nukus')
  static const TelegramCity nukus = _$nukus;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'karshi')
  static const TelegramCity karshi = _$karshi;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'termez')
  static const TelegramCity termez = _$termez;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'jizzakh')
  static const TelegramCity jizzakh = _$jizzakh;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'gulistan')
  static const TelegramCity gulistan = _$gulistan;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'navoi')
  static const TelegramCity navoi = _$navoi;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'urgench')
  static const TelegramCity urgench = _$urgench;

  /// A regional centre of Uzbekistan, by the id the app keeps it under.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const TelegramCity unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<TelegramCity> get serializer => _$telegramCitySerializer;

  const TelegramCity._(String name) : super(name);

  static BuiltSet<TelegramCity> get values => _$values;
  static TelegramCity valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class TelegramCityMixin = Object with _$TelegramCityMixin;
