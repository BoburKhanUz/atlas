import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The three ARB files carry the same texts (docs/plan/M3.md): every key in
/// each language, the same placeholders as Uzbek (the template), declared
/// in the template, and every plural with the forms its language needs.
void main() {
  Map<String, Object?> read(String language) =>
      (jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync()) as Map).cast<String, Object?>();

  final arbs = {
    for (final l in const ['uz', 'en', 'ru']) l: read(l),
  };
  Set<String> keys(Map<String, Object?> arb) => arb.keys.where((k) => !k.startsWith('@')).toSet();

  /// The placeholder names of [message]: `{name}`, and the selector of
  /// `{name, plural, …}`, at any depth; not a plural's form (`one{item}`).
  Set<String> placeholders(String message) =>
      RegExp(r'(?<![\w=])\{(\w+)(?=[},])').allMatches(message).map((m) => m.group(1)!).toSet();

  /// Each `{name, plural, …}` of [message] with its forms (`one`, `few`, `=0`).
  List<(String, Set<String>)> plurals(String message) {
    final found = <(String, Set<String>)>[];
    for (final m in RegExp(r'\{(\w+),\s*plural\s*,').allMatches(message)) {
      final forms = <String>{};
      var i = m.end;
      var depth = 0;
      final word = StringBuffer();
      while (i < message.length) {
        final c = message[i];
        if (c == '{') {
          if (depth == 0) forms.add(word.toString().trim());
          word.clear();
          depth++;
        } else if (c == '}') {
          if (depth == 0) break;
          depth--;
        } else if (depth == 0) {
          word.write(c);
        }
        i++;
      }
      found.add((m.group(1)!, forms));
    }
    return found;
  }

  const needed = {
    'uz': {'other'},
    'en': {'one', 'other'},
    'ru': {'one', 'few', 'many', 'other'},
  };

  test('each file names its language', () {
    for (final MapEntry(key: language, value: arb) in arbs.entries) {
      expect(arb['@@locale'], language);
    }
  });

  test('every key is in all three languages, none of them empty', () {
    final template = keys(arbs['uz']!);
    expect(template, isNotEmpty);
    for (final MapEntry(key: language, value: arb) in arbs.entries) {
      expect(keys(arb).difference(template), isEmpty, reason: 'keys in app_$language.arb that Uzbek lacks');
      expect(template.difference(keys(arb)), isEmpty, reason: 'keys app_$language.arb lacks');
      for (final key in keys(arb)) {
        expect((arb[key]! as String).trim(), isNotEmpty, reason: '$language $key');
      }
    }
  });

  test('every language has the same placeholders as Uzbek, and the template declares them', () {
    final uz = arbs['uz']!;
    for (final key in keys(uz)) {
      final names = placeholders(uz[key]! as String);
      final meta = (uz['@$key'] as Map?)?['placeholders'] as Map?;
      expect((meta?.keys ?? const <Object>[]).toSet(), names, reason: 'the declared placeholders of $key');
      for (final language in const ['en', 'ru']) {
        expect(placeholders(arbs[language]![key]! as String), names, reason: '$language $key');
      }
    }
  });

  test('every plural has the forms its language needs, on a number placeholder', () {
    final uz = arbs['uz']!;
    for (final MapEntry(key: language, value: arb) in arbs.entries) {
      for (final key in keys(arb)) {
        for (final (name, forms) in plurals(arb[key]! as String)) {
          expect(forms, containsAll(needed[language]!), reason: '$language $key');
          final type = (((uz['@$key'] as Map?)?['placeholders'] as Map?)?[name] as Map?)?['type'];
          expect(type, anyOf('int', 'num'), reason: '$key: the plural of $name needs a number');
        }
      }
    }
  });

  test('the plural check reads nested messages', () {
    final [(name, forms)] = plurals('{n, plural, one{{n} вещь} few{{n} вещи} many{{n} вещей} other{{n} вещи}}');
    expect(name, 'n');
    expect(forms, {'one', 'few', 'many', 'other'});
    expect(placeholders('{n, plural, =0{Yo‘q} other{{n} ta, {name}}}'), {'n', 'name'});
    expect(placeholders('{n, plural, one{item} other{items}}'), {'n'});
  });
}
