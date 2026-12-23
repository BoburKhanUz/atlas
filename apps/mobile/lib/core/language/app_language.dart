import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';

/// The three languages of the app (docs/plan/M3.md). [name] is the code the
/// server reads (`Accept-Language`, the profile's `language`).
enum AppLanguage {
  uz,
  en,
  ru;

  Locale get locale => Locale(name);

  /// The language of a locale or language tag (`ru`, `ru-RU`, `uz_Latn_UZ`),
  /// or null when it is none of the three.
  static AppLanguage? fromTag(String? tag) {
    if (tag == null) return null;
    final primary = tag.trim().split(RegExp('[-_]')).first.toLowerCase();
    for (final l in values) {
      if (l.name == primary) return l;
    }
    return null;
  }
}

extension AppLanguageNames on AppLanguage {
  /// The language's own name, the same in every language.
  String nameIn(AppLocalizations l) => switch (this) {
    AppLanguage.uz => l.languageNameUz,
    AppLanguage.en => l.languageNameEn,
    AppLanguage.ru => l.languageNameRu,
  };

  /// The first screen's line under the name, in the language itself.
  String lineIn(AppLocalizations l) => switch (this) {
    AppLanguage.uz => l.languageLineUz,
    AppLanguage.en => l.languageLineEn,
    AppLanguage.ru => l.languageLineRu,
  };
}

/// The language the app shows right now, and the one it asks the server to
/// answer in. Only [AppLanguageController] changes it; the HTTP layer and
/// the app widget read it.
class CurrentLanguage extends ChangeNotifier {
  CurrentLanguage([AppLanguage initial = AppLanguage.uz]) : _value = initial {
    AppStrings.use(initial.locale);
  }

  AppLanguage _value;

  AppLanguage get value => _value;

  set value(AppLanguage next) {
    if (next == _value) return;
    _value = next;
    // Before the listeners rebuild, so texts made outside widgets follow.
    AppStrings.use(next.locale);
    notifyListeners();
  }
}
