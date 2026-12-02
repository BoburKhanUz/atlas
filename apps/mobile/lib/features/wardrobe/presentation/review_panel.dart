import 'package:atlas_api/atlas_api.dart' show WardrobeItem;
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../data/analysis_review.dart';
import '../data/item_edit.dart';
import 'wardrobe_labels.dart';

/// Uzbek name of an attribute.
String attributeName(ItemAttribute a) => WardrobeLabels.field(a.field);

/// The value of [a] in [draft], as Uzbek text ("—" when unknown).
String attributeValue(ItemDraft draft, ItemAttribute a) {
  final v = draft.valueOf(a);
  String one(String x) => switch (a) {
    ItemAttribute.category => WardrobeLabels.category(x),
    ItemAttribute.subcategory => WardrobeLabels.subcategory(x),
    ItemAttribute.colors => WardrobeLabels.color(x),
    ItemAttribute.pattern => WardrobeLabels.pattern(x),
    ItemAttribute.material => WardrobeLabels.material(x),
    ItemAttribute.style => WardrobeLabels.style(x),
    ItemAttribute.season => WardrobeLabels.season(x),
    ItemAttribute.sleeveLength => WardrobeLabels.sleeve(x),
    ItemAttribute.fit => WardrobeLabels.fit(x),
    ItemAttribute.formality => WardrobeLabels.formality(x),
    ItemAttribute.gender => WardrobeLabels.gender(x),
  };
  return switch (v) {
    final String s => one(s),
    final List<String> l when l.isNotEmpty => l.map(one).join(', '),
    _ => '—',
  };
}

/// High / medium / low confidence (thresholds: ConfidenceRules).
class ConfidenceChip extends StatelessWidget {
  const ConfidenceChip({super.key, required this.level});
  final ConfidenceLevel level;

  static String label(ConfidenceLevel l) => switch (l) {
    ConfidenceLevel.high => 'Yuqori ishonch',
    ConfidenceLevel.medium => 'O‘rta ishonch',
    ConfidenceLevel.low => 'Past ishonch',
  };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (level) {
      ConfidenceLevel.high => (AtlasColors.accentStrong, AtlasColors.successSoft),
      ConfidenceLevel.medium => (AtlasColors.textSecondary, AtlasColors.skeleton),
      ConfidenceLevel.low => (AtlasColors.warning, AtlasColors.warningSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AtlasRadii.pill)),
      child: Text(label(level), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg)),
    );
  }
}

/// "AI N ta xususiyatda ishonchsiz…": an amber notice with an info icon.
class ReviewBanner extends StatelessWidget {
  const ReviewBanner({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('review.banner'),
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.sm, AtlasSpacing.sm, AtlasSpacing.md, AtlasSpacing.sm),
      decoration: BoxDecoration(
        color: AtlasColors.warningSoft,
        borderRadius: BorderRadius.circular(AtlasCards.inner),
        border: Border.all(color: AtlasColors.reviewBadge.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LucideIcon(LucideGlyph.info, color: AtlasColors.warning, size: 22),
          const SizedBox(width: AtlasSpacing.xs),
          Expanded(
            child: Text(
              'AI $count ta xususiyatda ishonchsiz. Tekshirib, kerak bo‘lsa tuzating.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AtlasColors.warning, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The detected attributes in one card (the item mockup): the name on the
/// left, the value in bold on the right half. An attribute the AI was unsure
/// of and the user has not settled has an amber dot (read as its confidence)
/// and "To‘g‘ri" / "Tuzatish" under its name; a corrected one says "Siz
/// tuzatgansiz". [showBanner]: the amber notice above the card (a screen
/// that places [ReviewBanner] itself passes false).
class AttributeReviewList extends StatelessWidget {
  const AttributeReviewList({
    super.key,
    required this.item,
    required this.acknowledged,
    required this.onAcknowledge,
    required this.onEdit,
    this.showBanner = true,
    this.hideEmpty = false,
  });

  final WardrobeItem item;
  final Set<ItemAttribute> acknowledged;
  final void Function(ItemAttribute) onAcknowledge;
  final VoidCallback? onEdit;
  final bool showBanner;

  /// Leave out attributes with no value ("—") unless one needs checking
  /// (the item page; the add screen shows them all, to be filled in).
  final bool hideEmpty;

  @override
  Widget build(BuildContext context) {
    final draft = ItemDraft.of(item);
    final levels = confidenceLevels(item.confidences);
    final corrected = correctedAttributes(item);
    final toReview = attributesToReview(item, acknowledged: acknowledged);
    final rows = [
      for (final a in ItemAttribute.values)
        if (!hideEmpty || toReview.contains(a) || attributeValue(draft, a) != '—') a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBanner && toReview.isNotEmpty) ...[
          ReviewBanner(count: toReview.length),
          const SizedBox(height: AtlasSpacing.md),
        ],
        LooklyCard(
          opaque: true,
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xxs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, a) in rows.indexed)
                _Row(
                  key: Key('review.${a.field}'),
                  name: attributeName(a),
                  value: attributeValue(draft, a),
                  level: levels[a],
                  corrected: corrected.contains(a),
                  needsReview: toReview.contains(a),
                  last: i == rows.length - 1,
                  onAcknowledge: () => onAcknowledge(a),
                  onEdit: onEdit,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.name,
    required this.value,
    required this.level,
    required this.corrected,
    required this.needsReview,
    required this.last,
    required this.onAcknowledge,
    required this.onEdit,
  });

  final String name;
  final String value;
  final ConfidenceLevel? level;
  final bool corrected;
  final bool needsReview;
  final bool last;
  final VoidCallback onAcknowledge;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Only what asks for attention is tagged: a high confidence says nothing
    // new; a low one is a row to check (its dot) until the user confirms it,
    // and then needs no warning; a medium one keeps its chip.
    final tag = corrected
        ? const _Tag(label: 'Siz tuzatgansiz')
        : (level == ConfidenceLevel.medium ? const ConfidenceChip(level: ConfidenceLevel.medium) : null);
    final valueStyle = text.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 15);
    final nameBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (needsReview) ...[
              Semantics(
                label: ConfidenceChip.label(ConfidenceLevel.low),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: AtlasColors.reviewDot, shape: BoxShape.circle),
                ),
              ),
              const SizedBox(width: AtlasSpacing.xs),
            ],
            Flexible(
              child: Text(name, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
            ),
          ],
        ),
        if (needsReview)
          // Under the name's text (past the dot); each word's own padding
          // is xs, so the first starts where the name does.
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Wrap(
              children: [
                _Action(label: 'To‘g‘ri', onTap: onAcknowledge),
                if (onEdit != null) _Action(label: 'Tuzatish', onTap: onEdit!),
              ],
            ),
          ),
      ],
    );
    final valueBlock = Wrap(
      spacing: AtlasSpacing.xs,
      runSpacing: AtlasSpacing.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(value, style: valueStyle),
        ?tag,
      ],
    );
    return Container(
      // A row to check ends with its 48 pt actions: they are its bottom room.
      padding: EdgeInsets.only(top: AtlasSpacing.xs, bottom: needsReview ? 0 : AtlasSpacing.xs),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: AtlasColors.hairline)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Name and value side by side, each half; when the value's longest
          // word or its tag would not fit in half (a narrow phone, large
          // text), the value goes under the name.
          final half = (box.maxWidth - AtlasSpacing.sm) / 2;
          if (half < _needs(context, valueStyle, tag != null)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                nameBlock,
                const SizedBox(height: AtlasSpacing.xxs),
                valueBlock,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: nameBlock),
              const SizedBox(width: AtlasSpacing.sm),
              Expanded(child: valueBlock),
            ],
          );
        },
      ),
    );
  }

  /// The width the value column needs: its longest word, and the tag on
  /// one line ("Siz tuzatgansiz", a confidence), at the current text size.
  double _needs(BuildContext context, TextStyle? valueStyle, bool tagged) {
    final scaler = MediaQuery.textScalerOf(context);
    double width(String s, TextStyle? style) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final word = value.split(RegExp(r'[\s,]+')).map((w) => width(w, valueStyle)).fold(0.0, (a, b) => a > b ? a : b);
    if (!tagged) return word;
    final tagLabel = corrected ? 'Siz tuzatgansiz' : ConfidenceChip.label(ConfidenceLevel.medium);
    final tagWidth = width(tagLabel, Theme.of(context).textTheme.labelSmall) + 2 * AtlasSpacing.xs;
    return word > tagWidth ? word : tagWidth;
  }
}

/// "To‘g‘ri" / "Tuzatish": small violet words, each a 48 pt target.
class _Action extends StatelessWidget {
  const _Action({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs),
            child: Align(
              widthFactor: 1,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: AtlasColors.accent, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs, vertical: 2),
    decoration: BoxDecoration(color: AtlasColors.accentSoft, borderRadius: BorderRadius.circular(AtlasRadii.pill)),
    child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AtlasColors.accentStrong)),
  );
}
