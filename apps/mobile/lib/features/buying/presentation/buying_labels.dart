import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/profile/options.dart';

/// Texts of the buying check, in the app's language.
abstract final class BuyingLabels {
  static AppLocalizations get _l => AppStrings.current;

  /// Everyday words the approved screens use for two kinds ("Sviter",
  /// "Vetrovka").
  static String? _word(String? subcategory) => switch (subcategory) {
    'knit' => _l.buyingWordSweater,
    'windbreaker' => _l.buyingWordWindbreaker,
    _ => null,
  };

  static String kind(String subcategory) => _word(subcategory) ?? WardrobeLabels.subcategory(subcategory);

  static String pattern(String v) => v == 'solid' ? _l.buyingWordPlain : WardrobeLabels.pattern(v);

  /// A garment's name as the server wrote it ("Krem trikotaj"), with those
  /// words ("Krem sviter").
  static String name(String name) {
    for (final v in const ['knit', 'windbreaker']) {
      final from = WardrobeLabels.subcategory(v);
      final to = _word(v)!;
      if (from == to) continue;
      if (name.contains(from)) return name.replaceFirst(from, to);
      if (name.contains(from.toLowerCase())) return name.replaceFirst(from.toLowerCase(), to.toLowerCase());
    }
    return name;
  }

  /// The garment's type in general: "Sviter", else its category's word
  /// ("Ustki kiyim", "Ko‘ylak").
  static String type(String category, String? subcategory) =>
      _word(subcategory) ?? WardrobeLabels.singular(category) ?? category;

  /// "Ustki kiyim, klassik uslub"; the type alone for a style that is not
  /// known.
  static String typeAndStyle(String category, String? subcategory, String? style) {
    final t = type(category, subcategory);
    return knownStyle(style) ? _l.buyingStyleLine(t, style!) : t;
  }

  static bool knownStyle(String? style) => StyleOption.values.any((o) => o.wire == style);

  static String occasion(String v) => switch (v) {
    'work' => _l.occasionWork,
    'wedding' => _l.occasionWedding,
    'date' => _l.occasionDate,
    'travel' => _l.occasionTravel,
    'casual' => _l.occasionCasual,
    _ => _l.occasionOther,
  };

  /// When a check was made, on the phone's clock: "14:20" today, "Kecha"
  /// yesterday, else "3-yanvar".
  static String when(DateTime t, DateTime now) {
    final l = t.toLocal();
    final n = now.toLocal();
    // Calendar days, counted in UTC so a daylight-saving day of 23 or 25
    // hours is still one day.
    final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
    if (days <= 0) return clockTime(l);
    if (days == 1) return _l.stylistYesterday;
    return dayMonthOrYear(l, n);
  }

  /// Why something was refused. [remaining] is how many checks the server
  /// says are left today.
  static String failure(ApiFailure f, {int? remaining}) {
    if (f is! ApiHttpFailure) return f.userMessage;
    return switch (f.code) {
      // With checks left the server refused for another daily limit, which
      // only its own text explains.
      ApiErrorCode.aiQuotaExceeded => (remaining ?? 0) > 0 ? f.serverMessage ?? f.userMessage : _l.buyingNoneLeft,
      ApiErrorCode.rateLimited => _l.buyingTooMany,
      ApiErrorCode.aiUnavailable => _l.uploadBusy,
      _ => f.userMessage,
    };
  }
}
