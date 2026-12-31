import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/wardrobe_catalog.dart';
import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/garment_correction.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';
import 'buying_labels.dart';
import 'buying_parts.dart';
import 'check_controller.dart';

/// "Tuzatish" (owner's canvas, 2026-12-30): the kind, the main colour and
/// the pattern of a checked garment. The result is worked out again at once.
class CheckEditScreen extends ConsumerStatefulWidget {
  const CheckEditScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<CheckEditScreen> createState() => _CheckEditScreenState();
}

class _CheckEditScreenState extends ConsumerState<CheckEditScreen> {
  /// The colours offered at once, as the approved screen draws them.
  static const _colors = <String, Color>{
    'gray': AtlasColors.swatchGray,
    'black': AtlasColors.swatchBlack,
    'navy': AtlasColors.swatchNavy,
    'beige': AtlasColors.swatchBeige,
    'brown': AtlasColors.swatchBrown,
  };
  static const _patterns = ['solid', 'striped', 'checked'];

  /// The user's choices; null until the first.
  GarmentCorrection? _draft;

  /// The kind and the colour that stand first: as recognised, or as chosen
  /// in a sheet.
  String? _firstKind;
  String? _firstColor;
  ApiFailure? _refused;

  void _leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.checkItem(widget.id));

  Future<void> _save(GarmentCorrection draft) async {
    setState(() => _refused = null);
    final f = await ref.read(checkProvider(widget.id).notifier).correct(draft);
    if (!mounted) return;
    if (f == null) {
      _leave();
    } else {
      setState(() => _refused = f);
    }
  }

  Future<void> _otherKind(GarmentCorrection draft, List<String> shown) async {
    final chosen = await showChoiceSheet<String>(
      context,
      title: context.l10n.buyingEditKind,
      choices: [
        for (final kinds in WardrobeCatalog.subcategories.values)
          for (final k in kinds)
            if (!shown.contains(k)) k,
      ],
      current: draft.subcategory ?? '',
      label: BuyingLabels.kind,
      sheetKey: const Key('checkEdit.kinds'),
      keyOf: (k) => Key('checkEdit.kinds.$k'),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _draft = draft.withKind(chosen);
      _firstKind = chosen;
    });
  }

  Future<void> _otherColor(GarmentCorrection draft, List<String> shown) async {
    final chosen = await showChoiceSheet<String>(
      context,
      title: context.l10n.buyingEditColor,
      choices: [
        for (final c in WardrobeCatalog.colors)
          if (!shown.contains(c)) c,
      ],
      current: draft.color ?? '',
      label: WardrobeLabels.color,
      sheetKey: const Key('checkEdit.colors'),
      keyOf: (c) => Key('checkEdit.colors.$c'),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _draft = draft.withColor(chosen);
      _firstColor = chosen;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = ref.watch(checkProvider(widget.id));
    // Deleted or added to the wardrobe meanwhile: nothing left to correct.
    ref.listen(checkProvider(widget.id), (_, now) {
      if (now.deleted || (now.check?.addedItemId != null && now.working == null)) _leave();
    });
    final saving = s.working == CheckAction.correct;
    final top = _Header(onBack: saving ? null : _leave);
    final check = s.check;
    final garment = check?.garment;
    final Widget page;
    if (check == null || garment == null) {
      page = Scaffold(
        backgroundColor: context.palette.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              top,
              Expanded(
                child: switch (s.failure) {
                  final f? => ErrorStateView(
                    message: f.userMessage,
                    onRetry: () => unawaited(ref.read(checkProvider(widget.id).notifier).refresh()),
                  ),
                  null when check == null => const LoadingView(items: 1),
                  // No result to correct (a link to a check without one).
                  null => ErrorStateView(message: l.buyingGone),
                },
              ),
            ],
          ),
        ),
      );
    } else {
      page = _editor(check, garment, top, saving: saving, free: s.working == null);
    }
    return PopScope(
      canPop: !saving && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) _leave();
      },
      child: page,
    );
  }

  Widget _editor(PurchaseCheck check, CheckedGarment garment, Widget top, {required bool saving, required bool free}) {
    final l = context.l10n;
    final draft = _draft ?? GarmentCorrection.of(garment);
    final kinds = WardrobeCatalog.subcategoriesOf(draft.category);
    final firstKind = _firstKind ?? garment.subcategory;
    final shownKinds = [
      if (kinds.contains(firstKind)) firstKind!,
      for (final k in kinds)
        if (k != firstKind) k,
    ];
    final firstColor = _firstColor ?? garment.colors.firstOrNull;
    final shownColors = [if (firstColor != null && !_colors.containsKey(firstColor)) firstColor, ..._colors.keys];
    final pattern = garment.pattern;
    final shownPatterns = [..._patterns, if (pattern != null && !_patterns.contains(pattern)) pattern];

    void change(GarmentCorrection to) => setState(() => _draft = to);
    Widget section(CheckAttribute a, String title, List<Widget> chips) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AtlasSpacing.xs,
          runSpacing: AtlasSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            BuyingHeading(title),
            if (garment.unsure.contains(a)) _Unsure(key: Key('checkEdit.unsure.${a.name}')),
          ],
        ),
        // The chips reach 2 pt past what is seen of them on every side.
        const SizedBox(height: 10 - _Chip.reach),
        Wrap(spacing: AtlasSpacing.xs, runSpacing: AtlasSpacing.xs - 2 * _Chip.reach, children: chips),
      ],
    );

    return BuyingPage(
      key: const Key('checkEdit'),
      top: top,
      gap: 18,
      actions: [
        if (_refused case final f?)
          LooklyNotice(
            key: const Key('checkEdit.refused'),
            message: BuyingLabels.failure(f),
            liveRegion: true,
            compact: true,
          ),
        BuyingButton(
          key: const Key('checkEdit.save'),
          label: l.commonSave,
          glyph: LucideGlyph.check,
          loading: saving,
          onPressed: free ? () => unawaited(_save(draft)) : null,
        ),
      ],
      children: [
        Row(
          children: [
            GarmentGround(
              width: 92,
              height: 104,
              radius: 20,
              child: GarmentPicture(
                check.pictures.thumbnail,
                onExpired: ref.read(checkProvider(widget.id).notifier).pictureExpired,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: BuyingText(l.buyingEditBody, size: 14)),
          ],
        ),
        const SizedBox(height: 18),
        section(CheckAttribute.kind, l.buyingEditKind, [
          for (final k in shownKinds)
            _Chip(
              key: Key('checkEdit.kind.$k'),
              label: BuyingLabels.kind(k),
              selected: k == draft.subcategory,
              onTap: free ? () => change(draft.withKind(k)) : null,
            ),
          _Chip(
            key: const Key('checkEdit.kind.other'),
            label: l.buyingOtherKind,
            onTap: free ? () => unawaited(_otherKind(draft, shownKinds)) : null,
          ),
        ]),
        const SizedBox(height: 18 - _Chip.reach),
        section(CheckAttribute.colors, l.buyingEditColor, [
          for (final c in shownColors)
            _Chip(
              key: Key('checkEdit.color.$c'),
              label: WardrobeLabels.color(c),
              swatch: _colors[c] ?? WardrobeLabels.swatch(c),
              selected: c == draft.color,
              onTap: free ? () => change(draft.withColor(c)) : null,
            ),
          _Chip(
            key: const Key('checkEdit.color.other'),
            label: l.buyingOtherColor,
            onTap: free ? () => unawaited(_otherColor(draft, shownColors)) : null,
          ),
        ]),
        const SizedBox(height: 18 - _Chip.reach),
        section(CheckAttribute.pattern, l.buyingEditPattern, [
          for (final v in shownPatterns)
            _Chip(
              key: Key('checkEdit.pattern.$v'),
              label: BuyingLabels.pattern(v),
              selected: v == draft.pattern,
              onTap: free ? () => change(draft.withPattern(v)) : null,
            ),
        ]),
      ],
    );
  }
}

/// The back button and the title in the middle.
class _Header extends StatelessWidget {
  const _Header({required this.onBack});
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    // The buttons line up with the content (44 pt in each 48 pt target).
    padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.pageTop, AtlasSpacing.screen - 2, 0),
    child: Row(
      children: [
        RoundIconButton(
          key: const Key('checkEdit.back'),
          glyph: LucideGlyph.chevronLeft,
          label: context.l10n.commonBack,
          onPressed: onBack,
        ),
        Expanded(
          child: FittedTitle(
            context.l10n.buyingEditTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        // Balances the back button.
        const SizedBox(width: kAtlasMinTouchTarget),
      ],
    ),
  );
}

/// "Tekshiring": the AI was not sure of this.
class _Unsure extends StatelessWidget {
  const _Unsure({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AtlasSpacing.xxs),
    decoration: BoxDecoration(color: context.palette.warningSoft, borderRadius: BorderRadius.circular(15)),
    child: Text(
      context.l10n.wardrobeCheck,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 13, color: context.palette.warning),
    ),
  );
}

/// One choice: dark when [selected]; a colour, with its [swatch], in soft
/// violet with a violet edge.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.onTap, this.selected = false, this.swatch});
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final Color? swatch;

  /// How far the 48 pt touch area goes over and under the 44 pt chip.
  static const reach = 2.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final swatch = this.swatch;
    final (ground, edge, ink) = !selected
        ? (p.surface, BorderSide(color: p.hairline), p.textPrimary)
        : swatch == null
        ? (p.textPrimary, BorderSide(color: p.textPrimary), p.surface)
        : (p.accentSoft, BorderSide(color: p.accent, width: 2), p.textPrimary);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: onTap != null,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: reach),
          child: Material(
            color: ground,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: edge),
            child: InkWell(
              excludeFromSemantics: true,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(swatch == null ? 16 : 11, 6, swatch == null ? 16 : 15, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (swatch != null) ...[
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: swatch,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.textPrimary.withValues(alpha: 0.25)),
                          ),
                        ),
                        const SizedBox(width: AtlasSpacing.xs),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w600, color: ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
