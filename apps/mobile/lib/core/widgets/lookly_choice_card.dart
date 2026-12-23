import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lookly_card.dart';
import 'lookly_choice_pill.dart';
import 'lucide_icon.dart';

/// A wrap of choice pills (multi- or single-choice, decided by the caller's
/// [onToggle]); colours lead with their [swatch].
class OptionChips<T> extends StatelessWidget {
  const OptionChips({
    super.key,
    required this.options,
    required this.label,
    required this.isSelected,
    required this.onToggle,
    this.swatch,
    this.enabled = true,
    this.keyPrefix,
    this.keyOf,
    this.maxSelected,
  });

  final List<T> options;
  final String Function(T) label;
  final bool Function(T) isSelected;
  final void Function(T) onToggle;
  final Color Function(T)? swatch;
  final bool enabled;

  /// Test keys: `<keyPrefix>.<index>`, or [keyOf] of the option.
  final String? keyPrefix;
  final String Function(T)? keyOf;

  /// When this many options are selected, the unselected ones are disabled
  /// (selected ones stay tappable so they can be removed).
  final int? maxSelected;

  @override
  Widget build(BuildContext context) {
    final full = maxSelected != null && options.where(isSelected).length >= maxSelected!;
    return Wrap(
      spacing: AtlasSpacing.xs,
      children: [
        for (final (i, o) in options.indexed)
          LooklyChoicePill(
            key: keyOf != null ? Key(keyOf!(o)) : (keyPrefix == null ? null : Key('$keyPrefix.$i')),
            label: label(o),
            selected: isSelected(o),
            swatch: swatch?.call(o),
            onTap: enabled && (!full || isSelected(o)) ? () => onToggle(o) : null,
          ),
      ],
    );
  }
}

/// A white card of one question (the mockup's "Yoqadi" with a thumbs up,
/// "Yoqmaydi" with a thumbs down): the icon and title, the choices, and an
/// optional [note] with an info icon at the bottom.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.glyph,
    required this.title,
    required this.child,
    this.subtitle,
    this.note,
  });

  final LucideGlyph glyph;
  final String title;

  /// A grey line under the title, in line with it (a limit, "Ko‘pi bilan 20 ta").
  final String? subtitle;
  final Widget child;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasCards.padding, AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LucideIcon(glyph, size: _iconSize, color: context.palette.accent),
              const SizedBox(width: AtlasSpacing.xs),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(left: _iconSize + AtlasSpacing.xs),
              child: Text(subtitle!, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
            ),
          const SizedBox(height: AtlasSpacing.xxs),
          child,
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs, bottom: AtlasSpacing.xxs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LucideIcon(LucideGlyph.info, size: 20, color: context.palette.accent),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text(note!, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The title icon; the line under the title starts where the title does.
const double _iconSize = 24;
