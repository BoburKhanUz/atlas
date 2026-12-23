//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'language.g.dart';

class Language extends EnumClass {
  /// A language of the app: uz (Uzbek, Latin script), en (English), ru (Russian).
  @BuiltValueEnumConst(wireName: r'uz')
  static const Language uz = _$uz;

  /// A language of the app: uz (Uzbek, Latin script), en (English), ru (Russian).
  @BuiltValueEnumConst(wireName: r'en')
  static const Language en = _$en;

  /// A language of the app: uz (Uzbek, Latin script), en (English), ru (Russian).
  @BuiltValueEnumConst(wireName: r'ru')
  static const Language ru = _$ru;

  /// A language of the app: uz (Uzbek, Latin script), en (English), ru (Russian).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const Language unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<Language> get serializer => _$languageSerializer;

  const Language._(String name) : super(name);

  static BuiltSet<Language> get values => _$values;
  static Language valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class LanguageMixin = Object with _$LanguageMixin;
