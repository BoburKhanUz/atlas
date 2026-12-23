import 'package:flutter/foundation.dart';

import '../../l10n/l10n.dart';

/// What an AI content report ("Shikoyat", docs/plan/R4.md) names. Only
/// text the server itself holds can be reported: the report carries the
/// object's id, the reason and the note, never the text.
enum AiReportKind {
  /// A stylist answer in a conversation, by the message's id.
  stylistAnswer,

  /// The stylist's choice among a generation's outfits, by its pick id.
  outfitChoice,

  /// A saved outfit whose explanation the server marked as the stylist's,
  /// by the outfit's id.
  savedOutfit,

  /// The colour profile's current analysis, by the profile's id and its
  /// `analyzedAt`.
  colorProfile,
}

/// The reasons the sheet offers, in the owner's order (decision 2,
/// 2026-12-23).
enum AiReportReason {
  offensive,
  dangerous,
  wrong,
  other;

  /// The words the sheet shows.
  String get label => switch (this) {
    offensive => AppStrings.current.aiReasonOffensive,
    dangerous => AppStrings.current.aiReasonDangerous,
    wrong => AppStrings.current.aiReasonWrong,
    other => AppStrings.current.aiReasonOther,
  };
}

/// The reported object: its kind, its id and, for a colour profile, the
/// analysis the user saw.
@immutable
class AiReportTarget {
  const AiReportTarget.stylistAnswer(this.id) : kind = AiReportKind.stylistAnswer, analyzedAt = null;

  const AiReportTarget.outfitChoice(String pickId) : id = pickId, kind = AiReportKind.outfitChoice, analyzedAt = null;

  const AiReportTarget.savedOutfit(String outfitId) : id = outfitId, kind = AiReportKind.savedOutfit, analyzedAt = null;

  /// The colour profile [profileId] as analysed at [analyzedAt] (a new
  /// analysis keeps the id, so the time names the result).
  const AiReportTarget.colorProfile(String profileId, DateTime this.analyzedAt)
    : id = profileId,
      kind = AiReportKind.colorProfile;

  final AiReportKind kind;
  final String id;

  /// A colour profile's analysis time, as the server answered it; null for
  /// the other kinds.
  final DateTime? analyzedAt;

  @override
  bool operator ==(Object other) =>
      other is AiReportTarget && other.kind == kind && other.id == id && other.analyzedAt == analyzedAt;

  @override
  int get hashCode => Object.hash(kind, id, analyzedAt);

  @override
  String toString() => 'AiReportTarget(${kind.name}, $id)';
}

/// The optional note's rules, as the server applies them.
abstract final class AiReportNote {
  /// At most this many characters of the trimmed note, counted like the
  /// server (UTF-16 code units: an emoji counts two).
  static const maxLength = 500;

  /// The note's length as the server counts it: the trimmed text's UTF-16
  /// code units.
  static int lengthOf(String input) => input.trim().length;

  /// The note to send: trimmed, null when nothing is left.
  static String? toSend(String input) {
    final note = input.trim();
    return note.isEmpty ? null : note;
  }
}
