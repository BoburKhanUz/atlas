import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/theme_preference.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lucide_icon.dart';

/// Profile's "Mavzu": the app's look — the phone's (Tizim), light or dark —
/// with the current choice beside it; a tap opens the three choices. It
/// brings its own gap below it, as the morning reminder's setting does.
class ThemeSetting extends ConsumerWidget {
  const ThemeSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(themePreferenceProvider);
    final text = Theme.of(context).textTheme;
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: LooklyCard(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
        child: Semantics(
          button: true,
          label: context.l10n.themeRowSpoken(current.label),
          // excludeSemantics drops the InkWell's own action, so it is given here.
          onTap: () => _choose(context, ref),
          excludeSemantics: true,
          child: InkWell(
            key: const Key('profile.theme'),
            borderRadius: BorderRadius.circular(AtlasCards.inner),
            onTap: () => _choose(context, ref),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(AtlasRadii.md),
                      ),
                      child: Center(child: LucideIcon(LucideGlyph.contrast, size: 22, color: p.accent)),
                    ),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Text(
                        context.l10n.themeTitle,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: p.ink, fontSize: 17),
                      ),
                    ),
                    // At a large text size the value may take a line of its own.
                    Flexible(
                      child: Text(
                        current.label,
                        key: const Key('profile.theme.value'),
                        textAlign: TextAlign.end,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: p.accent),
                      ),
                    ),
                    const SizedBox(width: AtlasSpacing.xxs),
                    LucideIcon(LucideGlyph.chevronRight, color: p.ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    // Opening the choices is not a choice: no haptic here.
    final chosen = await showModalBottomSheet<ThemePreference>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      barrierColor: context.palette.scrim,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (context) => _ThemeSheet(current: ref.read(themePreferenceProvider)),
    );
    // Compared with the look as it is now, not as it was when the sheet opened.
    if (chosen == null || !context.mounted || chosen == ref.read(themePreferenceProvider)) return;
    unawaited(HapticFeedback.selectionClick());
    await ref.read(themePreferenceProvider.notifier).choose(chosen);
  }
}

class _ThemeSheet extends StatelessWidget {
  const _ThemeSheet({required this.current});
  final ThemePreference current;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      child: Column(
        key: const Key('profile.themeSheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xs),
            child: Text(
              context.l10n.themeTitle,
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: p.ink),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md),
              children: [
                for (final t in ThemePreference.values)
                  Semantics(
                    button: true,
                    selected: t == current,
                    label: t.label,
                    onTap: () => Navigator.of(context).pop(t),
                    excludeSemantics: true,
                    child: InkWell(
                      key: Key('profile.theme.${t.name}'),
                      borderRadius: BorderRadius.circular(AtlasCards.inner),
                      onTap: () => Navigator.of(context).pop(t),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.label,
                                style: text.titleMedium?.copyWith(
                                  fontWeight: t == current ? FontWeight.w800 : FontWeight.w600,
                                  color: t == current ? p.accent : p.ink,
                                ),
                              ),
                            ),
                            if (t == current) LucideIcon(LucideGlyph.check, color: p.accent),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
