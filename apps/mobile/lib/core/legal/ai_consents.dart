import 'package:flutter/foundation.dart';

import '../l10n/l10n.dart';

/// What a separate consent is for (docs/plan/A1-adults-and-consents.md):
/// each is given and withdrawn on its own, and neither is a condition of
/// having an account. Every AI function needs both.
enum ConsentPurpose {
  /// The AI service processes the clothing photos and stylist messages.
  aiProcessing,

  /// That data leaves Uzbekistan.
  crossBorder;

  /// The words the user agrees to beside the box or the switch.
  String get sentence => switch (this) {
    aiProcessing => AppStrings.current.aiConsentProcessing,
    crossBorder => AppStrings.current.aiConsentCrossBorder,
  };

  /// Its short name on the "Roziliklar" page.
  String get title => switch (this) {
    aiProcessing => AppStrings.current.consentsProcessingName,
    crossBorder => AppStrings.current.consentsCrossBorderName,
  };
}

/// One consent as the server holds it.
@immutable
class ConsentRecord {
  const ConsentRecord({required this.granted, this.grantedAt, this.withdrawnAt});

  /// In force now: given, not withdrawn, and to texts that still count.
  final bool granted;
  final DateTime? grantedAt;
  final DateTime? withdrawnAt;
}

/// The signed-in user's consents (GET /api/v1/consents).
@immutable
class AiConsents {
  const AiConsents(this.records);

  final Map<ConsentPurpose, ConsentRecord> records;

  /// A purpose the server did not list counts as not given.
  ConsentRecord of(ConsentPurpose purpose) => records[purpose] ?? const ConsentRecord(granted: false);

  /// The purposes not in force, in the order they are shown.
  List<ConsentPurpose> get missing => [
    for (final p in ConsentPurpose.values)
      if (!of(p).granted) p,
  ];

  /// The AI functions may be used.
  bool get allowAi => missing.isEmpty;
}
