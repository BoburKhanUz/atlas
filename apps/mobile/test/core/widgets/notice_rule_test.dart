import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// M5.21: one amber notice (`LooklyNotice`) on every screen, and no plain
/// text buttons on Home, Wardrobe and the outfit cards
/// (their actions are the approved pills).
void main() {
  List<String> offenders(RegExp rule, bool Function(String path) checked) {
    final found = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || !checked(f.path)) continue;
      for (final (i, line) in f.readAsLinesSync().indexed) {
        if (rule.hasMatch(line)) found.add('${f.path}:${i + 1}: ${line.trim()}');
      }
    }
    return found;
  }

  test('the amber wash is drawn only by the shared notice (and the few kept parts)', () {
    // Kept, with the number of uses and the reason: the colour's definition
    // (the light value in tokens; the theme's field, its constructor
    // parameter, its light and dark values and the dark value in palette, M4);
    // the network pill floating above the tab bar
    // (M5.19); the offline state's icon circle (M5.19); the item page's
    // "Past ishonch" tag and the review's confidence dot (a tag and a dot,
    // not a notice); the sign-in screens' info line, one of three tones
    // (error, info, success) drawn alike; the buying check's verdict "O‘ylab
    // ko‘ring" (one of three alike), the state pills of its list and the
    // "Tekshiring" tag of its correction page (BA2.6, the owner's canvas).
    const kept = {
      'lib/core/design/tokens.dart': 1,
      'lib/core/design/palette.dart': 5,
      'lib/core/widgets/lookly_notice.dart': 1,
      'lib/core/widgets/network_banner.dart': 1,
      'lib/core/widgets/state_views.dart': 1,
      'lib/core/widgets/form_scaffold.dart': 1,
      'lib/features/buying/presentation/buying_parts.dart': 1,
      'lib/features/buying/presentation/buying_screen.dart': 2,
      'lib/features/buying/presentation/check_edit_screen.dart': 1,
      'lib/features/wardrobe/presentation/edit_item_screen.dart': 1,
      'lib/features/wardrobe/presentation/review_panel.dart': 1,
    };
    final rule = RegExp(r'\bwarningSoft\b');
    final counts = <String, int>{};
    for (final hit in offenders(rule, (_) => true)) {
      final path = hit.substring(0, hit.indexOf(':'));
      counts[path] = (counts[path] ?? 0) + 1;
    }
    expect(counts, kept, reason: 'a new amber box: use LooklyNotice');
  });

  test('no plain text buttons on Home, Wardrobe and the outfit cards', () {
    const screens = {
      'lib/app/home/presentation/home_screen.dart',
      'lib/features/wardrobe/presentation/wardrobe_screen.dart',
      'lib/features/outfits/presentation/candidate_card.dart',
    };
    for (final s in screens) {
      expect(File(s).existsSync(), isTrue, reason: s);
    }
    final found = offenders(RegExp(r'\b(TextButton|AlertDialog)\b'), screens.contains);
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
