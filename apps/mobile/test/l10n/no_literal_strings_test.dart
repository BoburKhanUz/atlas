import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'literal_scanner.dart';

/// Every text the user sees comes from the ARB files (docs/plan/M3.md): a
/// literal in `lib/` that reads like text fails here, unless [notUserText]
/// names it with the reason it is never shown. A whole file is named with
/// `'*'`.
///
/// To fix a failure: move the text to `lib/l10n/app_uz.arb` (and `app_en`,
/// `app_ru`) and read it through `context.l10n` or `AppStrings.current`.
const notUserText = <String, Set<String>>{
  // Crash reports for our own server log: Android's tombstone and stack
  // formats, never shown.
  'lib/core/logging/android_crashes.dart': {'*'},
  // The developer's configuration errors (a build that cannot start).
  'lib/core/config/environment_config.dart': {'*'},
  // HTTP header names and values, and the redaction marker of crash reports.
  'lib/core/config/client_platform.dart': {'X-Lookly-Platform'},
  'lib/core/network/interceptors.dart': {'Accept', r'Bearer $'},
  // The X-Atlas-Client header's value and the generated operation's
  // security entry (wire values in maps).
  'lib/core/network/api_client.dart': {'mobile'},
  'lib/core/session/session_controller.dart': {'mobile'},
  'lib/core/logging/crash_reporter.dart': {'mobile', 'Bearer [REDACTED]'},
  'lib/core/profile/profile_repository.dart': {'http', 'bearer', 'bearerAuth'},
  // An occasion's id to its picture's file name.
  'lib/app/home/presentation/home_screen.dart': {'work', 'meeting', 'wedding', 'travel', 'casual', 'other'},
  // A wire value the generated parser needs and the app never shows.
  'lib/features/outfits/data/generated_outfits.dart': {'placeholder'},
  // A byte signature in a photo's header.
  'lib/core/media/image_probe.dart': {'Exif'},
  // The font family's name.
  'lib/core/design/typography.dart': {'Manrope'},
  // The device name sent to the server for the user's list of sessions; a
  // product name, the same in every language.
  'lib/core/session/providers.dart': {'Android'},
  // The brand, its web address and the stores' names: names, the same in
  // every language.
  'lib/core/widgets/atlas_brand.dart': {'Lookly'},
  'lib/features/about/presentation/about_screen.dart': {r'© $ Lookly'},
  'lib/features/outfits/data/outfit_share_card.dart': {'Lookly', 'lookly.uz'},
  'lib/features/update/presentation/optional_update_sheet.dart': {'App Store', 'Google Play'},
  'lib/features/update/presentation/update_screen.dart': {'App Store', 'Google Play'},
  // The month names of the HTTP `Date` header (RFC 7231), parsed.
  'lib/features/outfits/data/outfits_repository.dart': {
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  },
  // Reasons written to the app's log only.
  'lib/features/auth/presentation/email_code_state.dart': {'e-mail code not sent', 'e-mail code not accepted'},
  'lib/features/outfits/presentation/generate_controller.dart': {
    'not read further: the app left the screen',
    'still pending after a minute; not read further',
    r'not read: $',
    'done without an outfit; nothing shown',
  },
  'lib/features/wardrobe/data/studio_cutout.dart': {
    'no pixels',
    'no garment',
    'too little of a garment',
    'garment too small',
    'not encoded',
    r'not composed ($)',
  },
};

void main() {
  test('no literal user-facing text in lib/', () {
    final found = <String>[];
    final used = <String, Set<String>>{};
    final files =
        Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart') && !f.path.startsWith('lib/l10n/'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final path = file.path;
      final allowed = notUserText[path] ?? const <String>{};
      if (allowed.contains('*')) {
        used.putIfAbsent(path, () => {}).add('*');
        continue;
      }
      for (final literal in scanStrings(file.readAsStringSync())) {
        if (!literal.looksLikeText) continue;
        if (allowed.contains(literal.text)) {
          used.putIfAbsent(path, () => {}).add(literal.text);
          continue;
        }
        found.add('$path:$literal');
      }
    }
    expect(found, isEmpty, reason: 'texts to move to lib/l10n/app_*.arb:\n${found.join('\n')}');
    // The list keeps no entry that no longer matches anything.
    for (final MapEntry(key: path, value: texts) in notUserText.entries) {
      for (final text in texts) {
        expect(used[path] ?? const <String>{}, contains(text), reason: '$path no longer has «$text»');
      }
    }
  });

  group('the scanner', () {
    List<String> texts(String source) => [
      for (final l in scanStrings(source))
        if (l.looksLikeText) l.text,
    ];

    test('finds words a person reads, in a widget, a notifier or a constant', () {
      expect(texts("const a = 'Saqlab bo‘lmadi.';"), ['Saqlab bo‘lmadi.']);
      expect(texts("Text('Saqlash')"), ['Saqlash']);
      expect(texts("Text('yoki')"), ['yoki'], reason: 'a lone word given to Text');
      expect(texts("Semantics(label: 'orqaga')"), ['orqaga'], reason: 'a lone word given to a label');
      expect(texts("final s = 'Ob-havo';"), ['Ob-havo']);
      expect(texts("x = 'two words';"), ['two words']);
      expect(texts("x = 'Выберите язык';"), ['Выберите язык']);
      expect(texts(r"x = '$count ta kiyim';"), [r'$ ta kiyim'], reason: 'interpolation is one placeholder');
      expect(texts(r"x = 'a ${f('Ichki matn')} b';"), ['Ichki matn'], reason: 'a string inside an interpolation');
      expect(texts("x = '''Ko‘p\nqatorli''';"), ['Ko‘p\nqatorli']);
      expect(texts("x = c ? 'Ha' : 'Yo‘q';"), ['Ha', 'Yo‘q'], reason: 'a ternary is not a map');
      expect(texts("x = 'Bir ' 'ikki';"), ['Bir ikki'], reason: 'adjacent literals are one string');
      expect(texts("x = 'bir '\n    // a comment\n    r'ikki';"), ['bir ikki']);
      expect(texts(r"x = 'Saqlab bo\u2018lmadi';"), ['Saqlab bo‘lmadi'], reason: 'an escape is its character');
      expect(texts(r"x = '\u0432\u0445\u043e\u0434';"), ['вход'], reason: 'escapes that make Cyrillic');
      expect(texts(r"x = 'caf\u{E9}';"), ['café']);
      expect(texts(r"Row(spoken: '$a: $b dan $c')"), [r'$: $ dan $'], reason: 'a screen reader’s text');
      expect(texts("Bar(caption: 'rasm')"), ['rasm']);
      expect(texts("Semantics(semanticsValue: 'yoqilgan')"), ['yoqilgan']);
      expect(texts("Empty(actionLabel: 'ochish')"), ['ochish'], reason: 'a name ending in Label');
      expect(texts("const m = {'work': 'ish', 'date': 'uchrashuv'};"), ['ish', 'uchrashuv'], reason: 'map values');
      expect(texts("Semantics(value: busy ? 'bajarilmoqda' : null)"), ['bajarilmoqda'], reason: 'a ternary value');
      expect(texts("f(label: g('id'), x: 'y')"), isEmpty, reason: 'only the named argument’s own value');
    });

    test('leaves out what is never shown', () {
      expect(texts("AppLog.warn('upload failed (\${e.runtimeType})');"), isEmpty);
      expect(texts("throw StateError('no reply scripted');"), isEmpty);
      expect(texts("const k = Key('profile.logout');"), isEmpty);
      expect(texts("final m = {'Content Type': 1};"), isEmpty, reason: 'a map key');
      expect(texts("x = 'smart_casual';"), isEmpty);
      expect(texts("x = 'image/jpeg';"), isEmpty);
      expect(texts("x = 'assets/brand/mark.png';"), isEmpty);
      expect(texts("x = RegExp(r'Exception|Error: stack');"), isEmpty);
      expect(texts('// Bu izoh\nx = 1; /* Bu ham /* ichki */ izoh */'), isEmpty);
      expect(texts("x = '42 %';"), isEmpty);
      expect(texts(r"String toString() => 'City($id)';"), isEmpty, reason: 'a debug form');
      expect(texts("String toString() => 'ProfileData';"), isEmpty, reason: 'toString');
      expect(texts(r"String describe() => 'session ended ($r)'; final x = 'Ikki so‘z';"), ['Ikki so‘z']);
      expect(texts("headers['Accept-Language'] = v;"), isEmpty, reason: 'a subscript');
      expect(texts("const m = {'work': x, 'date': y};"), isEmpty, reason: 'map keys');
      expect(texts(r"f(a ? 'image/png' : 'jpeg')"), isEmpty, reason: 'a ternary of wire values');
      expect(texts("x = ['Bir'];"), ['Bir'], reason: 'a list, not a subscript');
    });
  });
}
