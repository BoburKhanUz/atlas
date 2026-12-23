//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'ai_report_reason.g.dart';

class AiReportReason extends EnumClass {
  /// The reason the user picked, in the sheet's order: offensive (Haqoratli yoki noo‘rin), dangerous (Xavfli maslahat), wrong (Noto‘g‘ri yoki ma’nosiz), other (Boshqa).
  @BuiltValueEnumConst(wireName: r'offensive')
  static const AiReportReason offensive = _$offensive;

  /// The reason the user picked, in the sheet's order: offensive (Haqoratli yoki noo‘rin), dangerous (Xavfli maslahat), wrong (Noto‘g‘ri yoki ma’nosiz), other (Boshqa).
  @BuiltValueEnumConst(wireName: r'dangerous')
  static const AiReportReason dangerous = _$dangerous;

  /// The reason the user picked, in the sheet's order: offensive (Haqoratli yoki noo‘rin), dangerous (Xavfli maslahat), wrong (Noto‘g‘ri yoki ma’nosiz), other (Boshqa).
  @BuiltValueEnumConst(wireName: r'wrong')
  static const AiReportReason wrong = _$wrong;

  /// The reason the user picked, in the sheet's order: offensive (Haqoratli yoki noo‘rin), dangerous (Xavfli maslahat), wrong (Noto‘g‘ri yoki ma’nosiz), other (Boshqa).
  @BuiltValueEnumConst(wireName: r'other')
  static const AiReportReason other = _$other;

  /// The reason the user picked, in the sheet's order: offensive (Haqoratli yoki noo‘rin), dangerous (Xavfli maslahat), wrong (Noto‘g‘ri yoki ma’nosiz), other (Boshqa).
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const AiReportReason unknownDefaultOpenApi = _$unknownDefaultOpenApi;

  static Serializer<AiReportReason> get serializer => _$aiReportReasonSerializer;

  const AiReportReason._(String name) : super(name);

  static BuiltSet<AiReportReason> get values => _$values;
  static AiReportReason valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class AiReportReasonMixin = Object with _$AiReportReasonMixin;
