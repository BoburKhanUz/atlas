import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';

export '../../l10n/app_localizations.dart';

/// The texts of the app's language for a widget (docs/plan/M3.md). Reading
/// them through the context rebuilds the widget when the language changes.
extension AppLocalizationsOf on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// The texts of the app's language for code that runs without a
/// `BuildContext`: controllers, failures and the labels of domain values.
/// Always the language the app shows: [CurrentLanguage] sets it before the
/// screens rebuild in a new one.
abstract final class AppStrings {
  static AppLocalizations _current = lookupAppLocalizations(const Locale('uz'));

  static AppLocalizations get current => _current;

  static void use(Locale locale) => _current = lookupAppLocalizations(locale);
}

/// [message] as spans with its one placeholder drawn as [value]: the words
/// around it plain, the value in its own style (an address in bold, the word
/// to type). Each language puts the value where its grammar needs it.
List<InlineSpan> spansAround(String Function(String value) message, InlineSpan value) {
  const mark = '\u0000';
  final parts = message(mark).split(mark);
  return [
    for (final (i, part) in parts.indexed) ...[if (i > 0) value, if (part.isNotEmpty) TextSpan(text: part)],
  ];
}
