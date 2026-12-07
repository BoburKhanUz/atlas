import 'package:atlas_api/atlas_api.dart' show ColorAnalysisResponseColorProfileContrastLevel;

/// The generated client types several nullable strings (`anyOf: [string,
/// null]`) as this wrapper; [text] reads the string (or null).
extension NullableText on ColorAnalysisResponseColorProfileContrastLevel? {
  String? get text => this?.anyOf.values.values.whereType<String>().firstOrNull;
}
