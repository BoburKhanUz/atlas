import 'dart:async';

import 'package:flutter/semantics.dart' show AttributedString, LocaleStringAttribute;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/language/app_language.dart';
import '../../../core/widgets/lucide_icon.dart';

/// What stands before a language's name: its round flag (the first screen,
/// `design/m3-language-screen.jpg`) or its code on a lavender circle (the
/// profile, `design/m3-language-profile.jpg`).
enum LanguageBadge { flag, code }

extension _Flag on AppLanguage {
  String get flagAsset => 'assets/flags/$name.webp';
}

/// One language of the two mockups: a white card (a soft violet one with a
/// violet edge when chosen), the badge, the name with an optional line under
/// it, and the round mark at the end (violet with a check when chosen).
/// Read aloud as one choice of a group, with its state.
class LanguageOption extends StatelessWidget {
  const LanguageOption({
    super.key,
    required this.language,
    required this.selected,
    required this.badge,
    required this.onTap,
    this.line,
    this.lineInLanguage = false,
  });

  final AppLanguage language;
  final bool selected;
  final LanguageBadge badge;
  final String? line;

  /// The [line] is in [language] itself (the first screen's "Русский
  /// язык"), not in the app's language (the profile's "phone language").
  final bool lineInLanguage;

  /// Null: disabled.
  final VoidCallback? onTap;

  AttributedString _spoken(String name) {
    AttributedString inLanguage(String s) => AttributedString(
      s,
      attributes: [
        LocaleStringAttribute(
          range: TextRange(start: 0, end: s.length),
          locale: language.locale,
        ),
      ],
    );
    final spokenName = inLanguage(name);
    return switch (line) {
      null => spokenName,
      final line => spokenName + AttributedString(', ') + (lineInLanguage ? inLanguage(line) : AttributedString(line)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = language.nameIn(context.l10n);
    final radius = BorderRadius.circular(AtlasCards.radius);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      enabled: onTap != null,
      // A screen reader says the name in its own language's voice.
      attributedLabel: _spoken(name),
      onTap: onTap == null ? null : _tap,
      excludeSemantics: true,
      child: Material(
        color: selected ? context.palette.accentSoft : context.palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? context.palette.accentVivid : context.palette.hairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap == null ? null : _tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
              child: Row(
                children: [
                  _Badge(language: language, badge: badge),
                  const SizedBox(width: AtlasSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.palette.ink,
                            fontSize: 20,
                          ),
                        ),
                        if (line case final line?)
                          Text(line, style: text.bodyLarge?.copyWith(color: context.palette.textSecondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: AtlasSpacing.sm),
                  _Mark(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _tap() {
    if (!selected) unawaited(HapticFeedback.selectionClick());
    onTap!();
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.language, required this.badge});
  final AppLanguage language;
  final LanguageBadge badge;

  static const double size = 48;

  @override
  Widget build(BuildContext context) => switch (badge) {
    LanguageBadge.flag => Container(
      width: size,
      height: size,
      // A white stripe (Russia's) keeps its edge on a white card.
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: context.palette.hairline),
      ),
      child: Image.asset(language.flagAsset, width: size, height: size, filterQuality: FilterQuality.medium),
    ),
    LanguageBadge.code => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: context.palette.lilac, shape: BoxShape.circle),
      child: Text(
        language.name.toUpperCase(),
        // Part of the badge: it keeps its size with large text.
        textScaler: TextScaler.noScaling,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.accent, fontSize: 18),
      ),
    ),
  };
}

class _Mark extends StatelessWidget {
  const _Mark({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? context.palette.accent : context.palette.surface,
      border: selected ? null : Border.all(color: context.palette.lavenderLine, width: 1.5),
    ),
    child: selected ? Center(child: LucideIcon(LucideGlyph.check, size: 18, color: context.palette.onAccent)) : null,
  );
}
