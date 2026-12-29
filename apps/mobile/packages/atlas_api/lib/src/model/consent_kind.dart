//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'consent_kind.g.dart';

class ConsentKind extends EnumClass {
  /// What a consent is for (docs/plan/A1-adults-and-consents.md). ai_processing: the user's clothing photos, stylist messages and the summary that goes with them are processed by the AI service. cross_border: that data is transferred abroad. Every AI function needs both. More kinds may be added: a client leaves out one it does not know.
  @BuiltValueEnumConst(wireName: r'ai_processing')
  static const ConsentKind aiProcessing = _$aiProcessing;

  /// What a consent is for (docs/plan/A1-adults-and-consents.md). ai_processing: the user's clothing photos, stylist messages and the summary that goes with them are processed by the AI service. cross_border: that data is transferred abroad. Every AI function needs both. More kinds may be added: a client leaves out one it does not know.
  @BuiltValueEnumConst(wireName: r'cross_border')
  static const ConsentKind crossBorder = _$crossBorder;

  /// What a consent is for (docs/plan/A1-adults-and-consents.md). ai_processing: the user's clothing photos, stylist messages and the summary that goes with them are processed by the AI service. cross_border: that data is transferred abroad. Every AI function needs both. More kinds may be added: a client leaves out one it does not know.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const ConsentKind unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<ConsentKind> get serializer => _$consentKindSerializer;

  const ConsentKind._(String name) : super(name);

  static BuiltSet<ConsentKind> get values => _$values;
  static ConsentKind valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class ConsentKindMixin = Object with _$ConsentKindMixin;
