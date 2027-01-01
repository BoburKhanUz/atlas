import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';
import 'buying_labels.dart';
import 'buying_parts.dart';

/// The result of a check (owner's canvas, 2026-12-30): what was recognised,
/// the verdict and what it rests on.
class CheckResultView extends StatelessWidget {
  const CheckResultView({
    super.key,
    required this.check,
    required this.garment,
    required this.result,
    required this.onPictureExpired,
    required this.onCorrect,
  });

  final PurchaseCheck check;
  final CheckedGarment garment;
  final CheckResult result;
  final VoidCallback onPictureExpired;

  /// Null: it cannot be corrected (added to the wardrobe).
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final sections = [
      _Seen(check: check, garment: garment, onPictureExpired: onPictureExpired, onCorrect: onCorrect),
      _Verdict(result: result),
      // "Shart emas" is about what the wardrobe already has.
      if (result.level != VerdictLevel.skip && (result.outfits.isNotEmpty || result.occasions.isNotEmpty))
        _Outfits(result: result, onPictureExpired: onPictureExpired),
      if (result.level == VerdictLevel.think && result.missing.isNotEmpty)
        _Missing(check: check, garment: garment, result: result, onPictureExpired: onPictureExpired),
      if (result.similar.isNotEmpty)
        _Compare(check: check, garment: garment, result: result, onPictureExpired: onPictureExpired),
      if (result.level == VerdictLevel.worthIt) ?_reasons(context),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in sections.indexed) ...[if (i > 0) const SizedBox(height: 18), s],
      ],
    );
  }

  Widget? _reasons(BuildContext context) {
    final l = context.l10n;
    final gap = result.gaps.firstOrNull;
    final kind = gap?.kinds.first.name;
    final rows = [
      if (gap != null && kind != null)
        (LucideGlyph.puzzle, l.buyingGapTitle, gap.season ? l.buyingGapSeason(kind) : l.buyingGapKind(kind)),
      if (result.similar.isEmpty) (LucideGlyph.copy, l.buyingUniqueTitle, l.buyingUniqueBody),
      if (result.matchesStyle)
        (
          LucideGlyph.heart,
          l.buyingStyleTitle,
          // Named only when most of the wardrobe has the garment's own
          // style: a match can also be a preferred style or one of the
          // same family.
          result.matchedStyle == garment.style && BuyingLabels.knownStyle(garment.style)
              ? l.buyingStyleBody(garment.style!)
              : l.buyingStyleNear,
        ),
    ];
    if (rows.isEmpty) return null;
    return Column(
      key: const Key('check.why'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BuyingHeading(l.buyingWhy),
        for (final (i, (glyph, title, line)) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: context.palette.hairline),
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LucideIcon(glyph, size: 22, color: context.palette.accent),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15, height: 1.35),
                        ),
                        const SizedBox(height: 2),
                        BuyingText(line, size: 14),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// What was recognised, and the way to correct it.
class _Seen extends StatelessWidget {
  const _Seen({required this.check, required this.garment, required this.onPictureExpired, required this.onCorrect});
  final PurchaseCheck check;
  final CheckedGarment garment;
  final VoidCallback onPictureExpired;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    return Row(
      children: [
        GarmentGround(
          width: 92,
          height: 104,
          radius: 20,
          child: GarmentPicture(check.pictures.thumbnail, onExpired: onPictureExpired),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The link's 48 pt reach below its line: the text stays in
              // the middle of the photo.
              if (check.addedItemId == null) const SizedBox(height: 10),
              BuyingTitle(BuyingLabels.name(garment.name), key: const Key('check.name'), size: 20),
              const SizedBox(height: 2),
              BuyingText(
                BuyingLabels.typeAndStyle(garment.category, garment.subcategory, garment.style),
                key: const Key('check.type'),
                size: 14,
              ),
              if (check.addedItemId == null)
                Semantics(
                  button: true,
                  child: InkWell(
                    key: const Key('check.correct'),
                    borderRadius: AtlasRadii.box,
                    onTap: onCorrect,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LucideIcon(LucideGlyph.pencil, size: 16, color: accent),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              context.l10n.buyingWrong,
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.result});
  final CheckResult result;

  @override
  Widget build(BuildContext context) {
    final (color, ground) = verdictColors(context, result.level);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: Key('check.verdict.${result.level.name}'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: ground, borderRadius: AtlasCards.shape),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                LucideIcon(
                  switch (result.level) {
                    VerdictLevel.worthIt => LucideGlyph.circleCheck,
                    VerdictLevel.think => LucideGlyph.circleHelp,
                    VerdictLevel.skip => LucideGlyph.circleX,
                  },
                  size: 28,
                  color: color,
                  stroke: 2.4,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FittedTitle(
                    result.levelLabel,
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontSize: 26, height: 1.2, letterSpacing: -0.52, color: color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AtlasSpacing.xs),
            BuyingText(result.text, color: context.palette.textPrimary),
          ],
        ),
      ),
    );
  }
}

/// "Kiyimlaringiz bilan": the best outfits and what they suit.
class _Outfits extends StatelessWidget {
  const _Outfits({required this.result, required this.onPictureExpired});
  final CheckResult result;
  final VoidCallback onPictureExpired;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BuyingHeading(context.l10n.buyingWithYours),
        const SizedBox(height: AtlasSpacing.sm),
        if (result.outfits.isNotEmpty)
          // The strip runs to the edges of the screen.
          SizedBox(
            height: 184,
            child: OverflowBox(
              minWidth: width,
              maxWidth: width,
              child: ListView.separated(
                key: const Key('check.outfits'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
                itemCount: result.outfits.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) => Semantics(
                  image: true,
                  label: context.l10n.buyingOutfit(i + 1),
                  excludeSemantics: true,
                  child: _OutfitGrid(members: result.outfits[i], onPictureExpired: onPictureExpired),
                ),
              ),
            ),
          ),
        if (result.outfits.isNotEmpty && result.occasions.isNotEmpty) const SizedBox(height: AtlasSpacing.sm),
        if (result.occasions.isNotEmpty)
          Wrap(
            spacing: AtlasSpacing.xs,
            runSpacing: AtlasSpacing.xs,
            children: [
              for (final o in result.occasions)
                Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(18)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        BuyingLabels.occasion(o.occasion),
                        style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, color: p.textPrimary),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${o.count}',
                        style: text.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: p.accent),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Up to four garments, two in a row.
class _OutfitGrid extends StatelessWidget {
  const _OutfitGrid({required this.members, required this.onPictureExpired});
  final List<OutfitMember> members;
  final VoidCallback onPictureExpired;

  @override
  Widget build(BuildContext context) {
    // Of more than four, the checked garment always stays.
    final shown = members.length <= 4
        ? members
        : [...members.where((m) => m.checked), ...members.where((m) => !m.checked)].take(4).toList();
    Widget cell(int i) => Expanded(
      child: i < shown.length
          ? SizedBox.expand(child: GarmentPicture(shown[i].picture, onExpired: onPictureExpired))
          : const SizedBox.shrink(),
    );
    Widget row(int from) => Expanded(child: Row(children: [cell(from), const SizedBox(width: 6), cell(from + 1)]));
    return GarmentGround(
      width: 150,
      height: 184,
      radius: 18,
      child: Column(children: [row(0), const SizedBox(height: 6), row(2)]),
    );
  }
}

/// "Obrazga nima yetishmayapti": the new garment, what the wardrobe has for
/// it and what it lacks.
class _Missing extends ConsumerWidget {
  const _Missing({required this.check, required this.garment, required this.result, required this.onPictureExpired});
  final PurchaseCheck check;
  final CheckedGarment garment;
  final CheckResult result;
  final VoidCallback onPictureExpired;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = context.palette;
    // Three in a row: an owned piece stands there when there is room.
    final have = result.missing.length == 1 ? result.owned.firstOrNull : null;
    final owned = have == null ? null : ref.watch(ownedPictureProvider(have)).value;
    final type = BuyingLabels.type(garment.category, garment.subcategory).toLowerCase();
    final tiles = [
      _Tile(
        label: l.buyingNewKind(type),
        child: GarmentPicture(check.pictures.thumbnail, onExpired: onPictureExpired),
      ),
      if (owned != null)
        _Tile(
          label: l.buyingHave,
          child: GarmentPicture(owned, onExpired: () => ref.invalidate(ownedPictureProvider(have!))),
        ),
      for (final m in result.missing.take(2))
        _Tile(
          key: Key('check.missing.${m.name}'),
          label: l.buyingKindMissing(m.name),
          missing: true,
          child: Center(
            child: LucideIcon(
              m == KeyKind.shoes ? LucideGlyph.footprints : LucideGlyph.shirt,
              size: 30,
              color: p.warning,
            ),
          ),
        ),
    ];
    return Column(
      key: const Key('check.lacks'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BuyingHeading(l.buyingMissingTitle),
        const SizedBox(height: AtlasSpacing.sm),
        LayoutBuilder(
          builder: (context, box) {
            final inRow = largeText(context) ? 2 : 3;
            final width = ((box.maxWidth - 10 * (inRow - 1)) / inRow).floorToDouble();
            return Wrap(
              spacing: 10,
              runSpacing: AtlasSpacing.sm,
              children: [for (final t in tiles) SizedBox(width: width, child: t)],
            );
          },
        ),
        const SizedBox(height: AtlasSpacing.sm),
        BuyingText(l.buyingMissingHint(result.missing.first.name), size: 14),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.label, required this.child, this.missing = false});
  final String label;
  final Widget child;
  final bool missing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Column(
        children: [
          if (missing)
            CustomPaint(
              foregroundPainter: const _Dashes(color: AtlasColors.missingEdge, radius: 18),
              child: Container(
                height: 118,
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18)),
                child: child,
              ),
            )
          else
            GarmentGround(
              height: 118,
              width: double.infinity,
              radius: 18,
              padding: const EdgeInsets.all(10),
              child: child,
            ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: missing ? FontWeight.w700 : FontWeight.w600,
              color: missing ? p.warning : p.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A dashed 2 pt edge.
class _Dashes extends CustomPainter {
  const _Dashes({required this.color, required this.radius});
  final Color color;
  final double radius;

  static const _dash = 6.0;
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1), Radius.circular(radius - 1)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in edge.computeMetrics()) {
      // A whole number of dashes: no short one where the edge closes.
      final step = m.length / (m.length / (_dash + _gap)).round();
      for (var at = 0.0; at < m.length - 0.01; at += step) {
        canvas.drawPath(m.extractPath(at, math.min(at + _dash, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color || old.radius != radius;
}

/// "Solishtiring": the garment beside the owned one most like it.
class _Compare extends StatelessWidget {
  const _Compare({required this.check, required this.garment, required this.result, required this.onPictureExpired});
  final PurchaseCheck check;
  final CheckedGarment garment;
  final CheckResult result;
  final VoidCallback onPictureExpired;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final like = result.similar.first;
    Widget side(String label, Widget picture) => Expanded(
      child: MergeSemantics(
        child: Column(
          children: [
            GarmentGround(
              height: 170,
              width: double.infinity,
              radius: 20,
              padding: const EdgeInsets.all(AtlasSpacing.sm),
              child: picture,
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelLarge),
          ],
        ),
      ),
    );
    return Column(
      key: const Key('check.compare'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BuyingHeading(l.buyingCompare),
        const SizedBox(height: AtlasSpacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            side(l.buyingInStore, GarmentPicture(check.pictures.thumbnail, onExpired: onPictureExpired)),
            const SizedBox(width: 10),
            side(
              // Not quite the same: the server's own word for how alike.
              like.nearDuplicate ? l.buyingHave : like.label,
              GarmentPicture(like.picture, onExpired: onPictureExpired),
            ),
          ],
        ),
        if (result.sameKind > 0) ...[
          const SizedBox(height: AtlasSpacing.sm),
          BuyingText(
            l.buyingSameKind(
              result.sameKind,
              (garment.subcategory == null
                      ? BuyingLabels.type(garment.category, null)
                      : BuyingLabels.kind(garment.subcategory!))
                  .toLowerCase(),
            ),
            size: 14,
          ),
        ],
      ],
    );
  }
}
