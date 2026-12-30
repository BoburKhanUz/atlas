import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/theme_preference.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lucide_icon.dart';

/// Profile's "Mavzu": the app's look — the phone's (Tizim), light or dark —
/// with the current choice beside it; a tap opens the three choices.
class ThemeSetting extends ConsumerWidget {
  const ThemeSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => LooklySettingsRow(
    key: const Key('profile.theme'),
    glyph: LucideGlyph.sunMoon,
    label: context.l10n.themeTitle,
    value: ref.watch(themePreferenceProvider).label,
    onTap: () => _choose(context, ref),
  );

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    // Opening the choices is not a choice: no haptic here.
    final chosen = await showChoiceSheet(
      context,
      title: context.l10n.themeTitle,
      choices: ThemePreference.values,
      current: ref.read(themePreferenceProvider),
      label: (t) => t.label,
      sheetKey: const Key('profile.themeSheet'),
      keyOf: (t) => Key('profile.theme.${t.name}'),
    );
    // Compared with the look as it is now, not as it was when the sheet opened.
    if (chosen == null || !context.mounted || chosen == ref.read(themePreferenceProvider)) return;
    unawaited(HapticFeedback.selectionClick());
    await ref.read(themePreferenceProvider.notifier).choose(chosen);
  }
}
