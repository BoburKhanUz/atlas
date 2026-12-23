import 'package:atlas_mobile/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

/// The plural forms read as each language says them (docs/plan/M3.md).
void main() {
  final uz = lookupAppLocalizations(const Locale('uz'));
  final en = lookupAppLocalizations(const Locale('en'));
  final ru = lookupAppLocalizations(const Locale('ru'));

  test('a wardrobe category for a screen reader: the count and the share', () {
    expect(uz.statsCategorySpoken('Poyabzal', 3, 21), 'Poyabzal: 3 ta, 21 foiz');
    expect(en.statsCategorySpoken('Shoes', 1, 5), 'Shoes: 1 item, 5 percent');
    expect(en.statsCategorySpoken('Shoes', 3, 21), 'Shoes: 3 items, 21 percent');
    expect(ru.statsCategorySpoken('Обувь', 1, 1), 'Обувь: 1 вещь, 1 процент');
    expect(ru.statsCategorySpoken('Обувь', 3, 22), 'Обувь: 3 вещи, 22 процента');
    expect(ru.statsCategorySpoken('Обувь', 11, 25), 'Обувь: 11 вещей, 25 процентов');
  });

  test('a meter for a screen reader: the value out of the most', () {
    expect(uz.statsPartSpoken('Mavsumlar', 20, 7), 'Mavsumlar: 20 dan 7');
    expect(en.statsPartSpoken('Seasons', 20, 7), 'Seasons: 7 of 20');
    expect(ru.statsPartSpoken('Сезоны', 20, 7), 'Сезоны: 7 из 20');
  });

  test('waits in Russian follow the number', () {
    expect(ru.waitMinutes(1), '1 минуту');
    expect(ru.waitMinutes(3), '3 минуты');
    expect(ru.waitMinutes(5), '5 минут');
    expect(ru.waitMinutes(21), '21 минуту');
    expect(en.waitSeconds(1), '1 second');
    expect(en.waitSeconds(45), '45 seconds');
  });
}
