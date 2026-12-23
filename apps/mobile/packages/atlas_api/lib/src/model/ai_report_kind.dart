//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'ai_report_kind.g.dart';

class AiReportKind extends EnumClass {
  /// What an AI content report (Shikoyat, docs/plan/R4.md) names: stylist_answer (a stylist answer in a conversation, by the message's id), outfit_choice (the stylist's choice among a generation's outfits, by its pickId), saved_outfit (a saved outfit whose explanation the server marked as the stylist's, by the outfit's id), color_profile (the colour profile's current analysis, by the profile's id and its analyzedAt).
  @BuiltValueEnumConst(wireName: r'stylist_answer')
  static const AiReportKind stylistAnswer = _$stylistAnswer;

  /// What an AI content report (Shikoyat, docs/plan/R4.md) names: stylist_answer (a stylist answer in a conversation, by the message's id), outfit_choice (the stylist's choice among a generation's outfits, by its pickId), saved_outfit (a saved outfit whose explanation the server marked as the stylist's, by the outfit's id), color_profile (the colour profile's current analysis, by the profile's id and its analyzedAt).
  @BuiltValueEnumConst(wireName: r'outfit_choice')
  static const AiReportKind outfitChoice = _$outfitChoice;

  /// What an AI content report (Shikoyat, docs/plan/R4.md) names: stylist_answer (a stylist answer in a conversation, by the message's id), outfit_choice (the stylist's choice among a generation's outfits, by its pickId), saved_outfit (a saved outfit whose explanation the server marked as the stylist's, by the outfit's id), color_profile (the colour profile's current analysis, by the profile's id and its analyzedAt).
  @BuiltValueEnumConst(wireName: r'saved_outfit')
  static const AiReportKind savedOutfit = _$savedOutfit;

  /// What an AI content report (Shikoyat, docs/plan/R4.md) names: stylist_answer (a stylist answer in a conversation, by the message's id), outfit_choice (the stylist's choice among a generation's outfits, by its pickId), saved_outfit (a saved outfit whose explanation the server marked as the stylist's, by the outfit's id), color_profile (the colour profile's current analysis, by the profile's id and its analyzedAt).
  @BuiltValueEnumConst(wireName: r'color_profile')
  static const AiReportKind colorProfile = _$colorProfile;

  /// What an AI content report (Shikoyat, docs/plan/R4.md) names: stylist_answer (a stylist answer in a conversation, by the message's id), outfit_choice (the stylist's choice among a generation's outfits, by its pickId), saved_outfit (a saved outfit whose explanation the server marked as the stylist's, by the outfit's id), color_profile (the colour profile's current analysis, by the profile's id and its analyzedAt).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const AiReportKind unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<AiReportKind> get serializer => _$aiReportKindSerializer;

  const AiReportKind._(String name) : super(name);

  static BuiltSet<AiReportKind> get values => _$values;
  static AiReportKind valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class AiReportKindMixin = Object with _$AiReportKindMixin;
