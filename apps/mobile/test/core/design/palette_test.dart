import 'dart:convert';
import 'dart:io';

import 'package:atlas_mobile/core/design/palette.dart';
import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens_test.dart' show contrast;

/// The text and icon pairs the screens paint, checked in both palettes
/// (WCAG 2.x: 4.5:1 for text, 3:1 for icons and large text).
Map<String, (Color, Color, double)> pairsOf(AtlasPalette p) {
  final haze = p.homeBackdrop.colors.first;
  return {
    'primary text on background': (p.textPrimary, p.background, 7),
    'primary text on surface': (p.textPrimary, p.surface, 7),
    'ink on background': (p.ink, p.background, 7),
    'ink on surface': (p.ink, p.surface, 7),
    'ink on the haze': (p.ink, haze, 7),
    'ink on lilac (the quiet fields)': (p.ink, p.lilac, 4.5),
    'ink on accent-soft (selected pills)': (p.ink, p.accentSoft, 4.5),
    'secondary text on background': (p.textSecondary, p.background, 4.5),
    'secondary text on surface': (p.textSecondary, p.surface, 4.5),
    'secondary text on the haze': (p.textSecondary, haze, 4.5),
    'secondary text on lilac': (p.textSecondary, p.lilac, 4.5),
    'accent text on surface (links, values)': (p.accent, p.surface, 4.5),
    'accent text on background': (p.accent, p.background, 4.5),
    'accent text on the haze': (p.accent, haze, 4.5),
    'accent icons on accent-soft tiles': (p.accent, p.accentSoft, 4.5),
    'accent text on lilac': (p.accent, p.lilac, 4.5),
    'accent-strong on accent-soft (selected chips)': (p.accentStrong, p.accentSoft, 4.5),
    'white on the accent fill (filled buttons, switches)': (p.onAccent, p.accentFill, 4.5),
    'white on the bright violet (selected pills)': (p.onAccent, p.accentBright, 4.5),
    'white on the violet card\'s ends': (p.onAccent, p.violetCard.colors.first, 4.5),
    'white on the violet card\'s bright end': (p.onAccent, p.violetCard.colors.last, 4.5),
    'muted text on the violet card': (p.onInkMuted, p.violetCard.colors.first, 4.5),
    'muted text on the violet card\'s bright end': (p.onInkMuted, p.violetCard.colors.last, 3),
    'white on the large pill\'s top (large text)': (p.onAccent, p.violetPill.colors.first, 3),
    'white on the large pill\'s deep end': (p.onAccent, p.violetPill.colors.last, 4.5),
    'white on the red pill\'s ends': (p.onAccent, p.dangerCard.colors.first, 4.5),
    'white on the red pill\'s light end': (p.onAccent, p.dangerCard.colors.last, 4.5),
    'error on surface': (p.error, p.surface, 4.5),
    'error on background': (p.error, p.background, 4.5),
    'error on error-soft': (p.error, p.errorSoft, 4.5),
    'warning on warning-soft': (p.warning, p.warningSoft, 4.5),
    'success on success-soft': (p.success, p.successSoft, 4.5),
    'success on surface': (p.success, p.surface, 4.5),
    'inactive tabs on the glass': (p.tabInactive, p.surface, 4.5),
    'inactive tabs on the haze': (p.tabInactive, haze, 4.5),
    'ink on the amber "Tekshiring" badge': (p.onReviewBadge, p.reviewBadge, 4.5),
    'the sign-in fields\' names and icons on their fill': (p.authFieldText, p.authFieldFill, 7),
    'the sign-in\'s line under the title on the haze': (p.authFieldText, haze, 4.5),
    'the phone sign-in\'s quiet grey on its page': (p.signInQuiet, p.signInGround, 4.5),
    'snack bar text on its inverse ground': (p.isDark ? p.background : p.surface, p.textPrimary, 7),
    'disabled icons on surface (3:1 in dark; decorative in light)': (p.textDisabled, p.surface, p.isDark ? 3 : 1),
    'violet focus outline on surface (3:1)': (p.accent, p.surface, 3),
    'the vivid violet (icons, numbers) on surface': (p.accentVivid, p.surface, 4.5),
    'the vivid violet on background': (p.accentVivid, p.background, 4.5),
    'the vivid violet on accent-soft (the legal numbers)': (p.accentVivid, p.accentSoft, 4.5),
    'the vivid violet as a focus ring on the sign-in fields': (p.accentVivid, p.authFieldFill, 3),
    'warning on surface': (p.warning, p.surface, 4.5),
    'warning on background': (p.warning, p.background, 4.5),
    'accent-strong on surface': (p.accentStrong, p.surface, 4.5),
    'accent-strong on success-soft': (p.accentStrong, p.successSoft, 4.5),
    'success on background': (p.success, p.background, 4.5),
    'disabled icons on background (3:1 in dark; decorative in light)': (p.textDisabled, p.background, p.isDark ? 3 : 1),
    'the ring around a colour swatch on surface (3:1 in dark; the approved light ring is decorative)': (
      p.swatchRing,
      p.surface,
      p.isDark ? 3 : 1,
    ),
  };
}

void main() {
  for (final (name, palette) in [('light', AtlasPalette.light), ('dark', AtlasPalette.dark)]) {
    group('$name palette contrast', () {
      pairsOf(palette).forEach((pair, c) {
        test('$pair ≥ ${c.$3}:1', () {
          final ratio = contrast(c.$1, c.$2);
          expect(ratio, greaterThanOrEqualTo(c.$3), reason: '$pair is ${ratio.toStringAsFixed(2)}:1');
        });
      });
    });
  }

  test('the light palette is the brand palette unchanged', () {
    const p = AtlasPalette.light;
    expect(p.background, AtlasColors.background);
    expect(p.surface, AtlasColors.surface);
    expect(p.textPrimary, AtlasColors.textPrimary);
    expect(p.textSecondary, AtlasColors.textSecondary);
    expect(p.ink, AtlasColors.ink);
    expect(p.accent, AtlasColors.accent);
    expect(p.accentFill, AtlasColors.accent);
    expect(p.homeBackdrop, AtlasColors.homeBackdrop);
    expect(p.shadows.tile, AtlasShadows.tile);
  });

  test('the dark palette keeps the brand violet on its filled and hero surfaces', () {
    const p = AtlasPalette.dark;
    expect(p.accentFill, AtlasColors.accent);
    expect(p.accentBright, AtlasColors.accentBright);
    expect(p.violetCard, AtlasColors.violetCard);
    expect(p.violetPill, AtlasColors.violetPill);
    expect(p.onAccent, AtlasColors.onAccent);
  });

  test('the bright violet is a fill only: on the dark cards it is too dark to read', () {
    const p = AtlasPalette.dark;
    expect(contrast(p.accentBright, p.surface), lessThan(3));
    expect(contrast(p.accentBright, p.accentSoft), lessThan(3));
    // So the screens paint text, icons and outlines in the vivid violet and
    // keep the bright violet for fills under white (the calendar's worn badge).
    final uses = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.startsWith('lib/core/design/')) continue;
      for (final (i, line) in f.readAsLinesSync().indexed) {
        if (line.contains('palette.accentBright')) uses.add('${f.path}:${i + 1}');
      }
    }
    expect(uses.map((u) => u.substring(0, u.lastIndexOf(':'))), [
      'lib/features/outfits/presentation/calendar_view.dart',
    ]);
  });

  test('photos keep their light studio backdrop in both palettes (baked into cut-outs)', () {
    expect(AtlasPalette.dark.cutout, AtlasColors.cutout);
    expect(AtlasPalette.light.cutout, AtlasColors.cutout);
  });

  test('the dark surfaces are dark and tinted, not an inverted light theme', () {
    const p = AtlasPalette.dark;
    for (final c in [p.background, p.surface, p.lilac, p.accentSoft, p.skeleton]) {
      expect(c.computeLuminance(), lessThan(0.05), reason: '$c');
    }
    // Violet-tinted: blue above red above green, as the brand's violet.
    for (final c in [p.background, p.surface]) {
      expect(c.b, greaterThan(c.g), reason: '$c');
    }
    expect(p.surface.computeLuminance(), greaterThan(p.background.computeLuminance()), reason: 'cards lift');
  });

  test('each theme carries its palette and the matching brightness', () {
    final light = AtlasTheme.light(), dark = AtlasTheme.dark();
    expect(light.extension<AtlasPalette>(), AtlasPalette.light);
    expect(dark.extension<AtlasPalette>(), AtlasPalette.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, AtlasDarkColors.background);
    expect(dark.colorScheme.primary, AtlasColors.accent);
    expect(dark.textTheme.bodyLarge!.color, AtlasDarkColors.textPrimary);
    expect(dark.textTheme.bodyMedium!.color, AtlasDarkColors.textSecondary);
    expect(light.textTheme.bodyLarge!.color, AtlasColors.textPrimary);
  });

  test('every scheme on/background pair of the dark theme meets 4.5:1', () {
    final s = AtlasTheme.dark().colorScheme;
    for (final (fg, bg, name) in [
      (s.onPrimary, s.primary, 'onPrimary/primary'),
      (s.onPrimaryContainer, s.primaryContainer, 'onPrimaryContainer'),
      (s.onSecondary, s.secondary, 'onSecondary'),
      (s.onTertiary, s.tertiary, 'onTertiary'),
      (s.onError, s.error, 'onError'),
      (s.onErrorContainer, s.errorContainer, 'onErrorContainer'),
      (s.onSurface, s.surface, 'onSurface'),
      (s.onSurfaceVariant, s.surface, 'onSurfaceVariant'),
      (s.inversePrimary, s.onSurface, 'snack bar action on its ground'),
    ]) {
      expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: name);
    }
  });

  test('status and navigation bar icons follow the look', () {
    final light = AtlasTheme.overlayOf(AtlasPalette.light), dark = AtlasTheme.overlayOf(AtlasPalette.dark);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.statusBarBrightness, Brightness.light);
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(dark.statusBarBrightness, Brightness.dark);
    expect(dark.systemNavigationBarColor, AtlasDarkColors.background);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
  });

  test('the Android launch screen on a dark phone has the dark background', () {
    final xml = File('android/app/src/main/res/values-night/colors.xml').readAsStringSync();
    String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    expect(xml, contains('<color name="brand_background">${hex(AtlasDarkColors.background)}</color>'));
  });

  test('Android 12 and later: the splash screen takes the brand background of each look', () {
    for (final dir in ['values-v31', 'values-night-v31']) {
      final xml = File('android/app/src/main/res/$dir/styles.xml').readAsStringSync();
      expect(
        xml,
        contains('<item name="android:windowSplashScreenBackground">@color/brand_background</item>'),
        reason: dir,
      );
    }
    // The colour itself per look: values/colors.xml and values-night/colors.xml (tested above).
    expect(File('android/app/src/main/res/values/colors.xml').readAsStringSync(), contains('name="brand_background"'));
  });

  test('the iPhone launch screen: white on a light phone, the dark background on a dark one', () {
    final storyboard = File('ios/Runner/Base.lproj/LaunchScreen.storyboard').readAsStringSync();
    expect(storyboard, contains('<color key="backgroundColor" name="LaunchBackground"/>'));
    expect(storyboard, contains('<namedColor name="LaunchBackground">'));
    final json = jsonDecode(
      File('ios/Runner/Assets.xcassets/LaunchBackground.colorset/Contents.json').readAsStringSync(),
    );
    final colors = (json as Map<String, dynamic>)['colors'] as List<dynamic>;
    Color of(Map<String, dynamic> entry) {
      final c = (entry['color'] as Map<String, dynamic>)['components'] as Map<String, dynamic>;
      int part(String k) => int.parse(c[k] as String);
      return Color.fromARGB(255, part('red'), part('green'), part('blue'));
    }

    final light = colors.cast<Map<String, dynamic>>().singleWhere((e) => e['appearances'] == null);
    final dark = colors.cast<Map<String, dynamic>>().singleWhere(
      (e) => (e['appearances'] as List<dynamic>?)?.any((a) => (a as Map)['value'] == 'dark') ?? false,
    );
    expect(of(light), const Color(0xFFFFFFFF));
    expect(of(dark), AtlasDarkColors.background);
  });
}
