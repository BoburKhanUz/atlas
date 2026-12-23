import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// GLOSSARY.md: an outfit the engine proposes is a candidate (Uzbek
/// "variant"); "suggestion" and "option" are the words to avoid for it, and
/// the stylist's pick is the "Stylist's choice".
void main() {
  Map<String, String> messages(String lang) => {
    for (final MapEntry(:key, :value) in (jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync()) as Map).entries)
      if (!(key as String).startsWith('@') && value is String) key: value,
  };

  test('English says neither "suggestion" nor "option" for an outfit', () {
    final avoided = RegExp(r'\b(suggestions?|options?)\b', caseSensitive: false);
    final found = {
      for (final MapEntry(:key, :value) in messages('en').entries)
        // The colour profile's estimate is advice, not an outfit.
        if (avoided.hasMatch(value) && key != 'selfieConsentEstimate') key: value,
    };
    expect(found, isEmpty);
  });

  test('the candidate and the stylist’s choice in each language', () {
    final en = messages('en');
    final ru = messages('ru');
    expect(en['candidateVariant'], 'Candidate {index}');
    expect(en['candidateChosen'], 'Stylist’s choice');
    expect(en['outfitsChosenAnnounce'], 'The stylist chose candidate {index}');
    expect(ru['candidateVariant'], 'Образ {index}');
    expect(ru['candidateChosen'], 'Выбор стилиста');
    expect(ru['outfitsChosenAnnounce'], 'Стилист выбрал образ {index}');
  });
}
