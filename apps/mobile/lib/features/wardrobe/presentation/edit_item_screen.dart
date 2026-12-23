import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/analysis/confidence_rules.dart';
import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_choice_pill.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../data/analysis_review.dart';
import '../data/item_edit.dart';
import '../data/wardrobe_catalog.dart';
import '../domain/wardrobe_item.dart';
import '../providers.dart';
import 'edit_item_controller.dart';
import 'item_images.dart';
import 'review_panel.dart';

/// Correct the analysed attributes (the owner's mockup
/// `design/m5-edit-item.png`): the item with how many attributes to check,
/// then one card per attribute with its choices. Only valid contract values
/// can be chosen (no "clear"); "Saqlash" sends one PATCH with just the
/// changes.
class EditItemScreen extends ConsumerWidget {
  const EditItemScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = editItemControllerProvider(id);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    // Opened on its own (a link, nothing below it), leaving goes to the item.
    void leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.wardrobeItem(id));
    ref.listen(provider.select((x) => x.status), (_, status) {
      if (status == EditStatus.saved) leave();
      if (status == EditStatus.notFound) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.editItemGone)));
        if (context.canPop()) {
          context.pop();
        } else {
          // Not while the editor is still coming in (a quick answer): the
          // wardrobe's tabs would be on screen twice for a moment.
          _afterEntry(context, () => context.go(AtlasRoutes.wardrobe));
        }
      }
    });
    final saving = s.status == EditStatus.saving;

    final body = switch (s.status) {
      EditStatus.loading => const LoadingView(),
      EditStatus.loadFailed => ErrorStateView(
        message: s.failure?.userMessage ?? context.l10n.editSomethingWrong,
        onRetry: c.retryLoad,
      ),
      EditStatus.notFound => const SizedBox.shrink(),
      _ => _Editor(state: s, controller: c),
    };
    return PopScope(
      // Opened on its own, system back leads to the item too instead of
      // closing the app; during a save it waits.
      canPop: !saving && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving && !context.canPop()) leave();
      },
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  // Through the route, so a running save keeps the screen.
                  onBack: saving ? null : () => context.canPop() ? Navigator.of(context).maybePop() : leave(),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs [then] once the route of [context] has finished coming in (at once
/// when it already has), if the screen is still there.
void _afterEntry(BuildContext context, VoidCallback then) {
  final animation = ModalRoute.of(context)?.animation;
  if (animation == null || animation.isCompleted) return then();
  void entered(AnimationStatus status) {
    if (!status.isCompleted) return;
    animation.removeStatusListener(entered);
    if (context.mounted) then();
  }

  animation.addStatusListener(entered);
}

/// The round frosted back button and the title centred (the mockup's top).
class _Header extends StatelessWidget {
  const _Header({required this.onBack});
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The circle lines up with the content (a 44 pt circle in a 48 pt target).
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.xxs, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          RoundIconButton(
            key: const Key('edit.back'),
            glyph: LucideGlyph.chevronLeft,
            label: context.l10n.commonBack,
            onPressed: onBack,
          ),
          Expanded(
            // Two lines rather than shortened on a narrow phone with large text.
            child: FittedTitle(
              context.l10n.editTitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          // Balances the back button, so the title sits in the middle.
          const SizedBox(width: kAtlasMinTouchTarget),
        ],
      ),
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({required this.state, required this.controller});
  final EditState state;
  final EditItemController controller;

  @override
  Widget build(BuildContext context) {
    final draft = state.draft!;
    final original = state.original!;
    final changes = state.changes;
    final toCheck = state.toCheck;
    final saving = state.status == EditStatus.saving;
    final problem = draft.problem;

    Widget section(ItemAttribute a, Widget choices, {String? hint}) => _Section(
      key: Key('edit.section.${a.field}'),
      title: attributeName(a),
      hint: hint,
      changed: changes.contains(a),
      toCheck: toCheck.contains(a),
      error: state.fieldErrors[a],
      child: choices,
    );

    Widget single(ItemAttribute a, List<String> options, String Function(String) label) => _Choices(
      keyPrefix: 'edit.${a.field}',
      options: options,
      label: label,
      selected: {?draft.valueOf(a) as String?},
      enabled: !saving,
      onTap: (v) => controller.set(a, v),
    );

    Widget multi(ItemAttribute a, List<String> options, String Function(String) label, int max) {
      final selected = (draft.valueOf(a)! as List<String>).toSet();
      return _Choices(
        keyPrefix: 'edit.${a.field}',
        options: options,
        label: label,
        selected: selected,
        enabled: !saving,
        disabled: (v) => !selected.contains(v) && selected.length >= max,
        swatch: a == ItemAttribute.colors ? WardrobeLabels.swatch : null,
        onTap: (v) {
          final current = draft.valueOf(a)! as List<String>;
          controller.set(a, current.contains(v) ? [...current.where((x) => x != v)] : [...current, v]);
        },
      );
    }

    final sections = [
      section(
        ItemAttribute.category,
        single(ItemAttribute.category, WardrobeCatalog.categories, WardrobeLabels.category),
      ),
      section(
        ItemAttribute.subcategory,
        single(ItemAttribute.subcategory, WardrobeCatalog.subcategoriesOf(draft.category), WardrobeLabels.subcategory),
        hint: problem == EditProblem.subcategoryMissing ? context.l10n.editSubcategoryHint : null,
      ),
      section(
        ItemAttribute.colors,
        multi(ItemAttribute.colors, WardrobeCatalog.colors, WardrobeLabels.color, EditLimits.maxColors),
        hint: context.l10n.editColorsHint(EditLimits.maxColors),
      ),
      section(
        ItemAttribute.season,
        multi(ItemAttribute.season, WardrobeCatalog.seasons, WardrobeLabels.season, EditLimits.maxSeasons),
        hint: context.l10n.editAtLeastOne,
      ),
      section(
        ItemAttribute.material,
        single(ItemAttribute.material, WardrobeCatalog.materials, WardrobeLabels.material),
      ),
      section(ItemAttribute.pattern, single(ItemAttribute.pattern, WardrobeCatalog.patterns, WardrobeLabels.pattern)),
      section(ItemAttribute.style, single(ItemAttribute.style, WardrobeCatalog.styles, WardrobeLabels.style)),
      section(
        ItemAttribute.sleeveLength,
        single(ItemAttribute.sleeveLength, WardrobeCatalog.sleeveLengths, WardrobeLabels.sleeve),
      ),
      section(ItemAttribute.fit, single(ItemAttribute.fit, WardrobeCatalog.fits, WardrobeLabels.fit)),
      section(
        ItemAttribute.formality,
        single(ItemAttribute.formality, WardrobeCatalog.formalities, WardrobeLabels.formality),
      ),
      section(ItemAttribute.gender, single(ItemAttribute.gender, WardrobeCatalog.genders, WardrobeLabels.gender)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          // Content scrolled up fades out under the header, and down into the
          // bar with "Saqlash", never cut hard.
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              final edge = rect.height <= 0 ? 0.0 : (AtlasSpacing.md / rect.height).clamp(0.0, 0.5);
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [AtlasColors.sheenClear, AtlasColors.ink, AtlasColors.ink, AtlasColors.sheenClear],
                stops: [0, edge, 1 - edge, 1],
              ).createShader(rect);
            },
            child: SingleChildScrollView(
              // The top and bottom padding are the fade's height, so nothing is
              // faded before a scroll.
              padding: const EdgeInsets.fromLTRB(
                AtlasSpacing.screen,
                AtlasSpacing.md,
                AtlasSpacing.screen,
                AtlasSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ItemCard(item: original, draft: draft, toCheck: toCheck.length),
                  for (final s in sections) ...[const SizedBox(height: AtlasCards.gap), s],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md),
          child: LooklyCard(
            padding: const EdgeInsets.all(AtlasSpacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.status == EditStatus.failed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AtlasSpacing.xs,
                      AtlasSpacing.xxs,
                      AtlasSpacing.xs,
                      AtlasSpacing.xs,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LucideIcon(LucideGlyph.circleAlert, size: 20, color: context.palette.error),
                        const SizedBox(width: AtlasSpacing.xs),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              state.failure?.userMessage ?? context.l10n.candidateSaveFailed,
                              key: const Key('edit.failure'),
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: context.palette.error, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                LooklyPillButton(
                  key: const Key('edit.save'),
                  label: state.status == EditStatus.failed ? context.l10n.commonRetry : context.l10n.commonSave,
                  glyph: state.status == EditStatus.failed ? LucideGlyph.refresh : LucideGlyph.check,
                  expand: true,
                  loading: saving,
                  onPressed: problem == null ? controller.save : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The item at the top: its photo, its name and how many attributes are
/// still to check (none: no notice).
class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.draft, required this.toCheck});
  final WardrobeItem item;
  final ItemDraft draft;
  final int toCheck;

  @override
  Widget build(BuildContext context) {
    final thumb = itemThumbnail(item);
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    // Large text on a narrow phone: a smaller photo and name, and the notice
    // across the card under them rather than squeezed beside the photo.
    final compact = scaler.scale(1) > 1.3 && MediaQuery.sizeOf(context).width < 360;
    final photo = compact ? 72.0 : 96.0;
    // Announced as it drops while attributes are changed.
    final tag = toCheck > 0
        ? Semantics(liveRegion: true, child: _CheckTag(label: context.l10n.editCheckCount(toCheck)))
        : null;
    return LooklyCard(
      key: const Key('edit.item'),
      padding: const EdgeInsets.all(AtlasSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: photo,
                height: photo,
                decoration: BoxDecoration(
                  color: context.palette.cutout,
                  borderRadius: BorderRadius.circular(AtlasCards.inner),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AtlasCards.inner),
                  child: thumb == null
                      ? const Center(child: LucideIcon(LucideGlyph.shirt, color: AtlasColors.textSecondary))
                      : Padding(
                          padding: const EdgeInsets.all(AtlasSpacing.xxs),
                          child: SignedImage(image: thumb, fit: BoxFit.contain),
                        ),
                ),
              ),
              const SizedBox(width: AtlasSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      WardrobeLabels.itemName(category: draft.category, subcategory: draft.subcategory),
                      key: const Key('edit.name'),
                      style: (compact ? text.titleLarge : text.headlineSmall)?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: context.palette.ink,
                      ),
                    ),
                    if (tag != null && !compact) ...[const SizedBox(height: AtlasSpacing.xs), tag],
                  ],
                ),
              ),
            ],
          ),
          if (tag != null && compact) ...[const SizedBox(height: AtlasSpacing.xs), tag],
        ],
      ),
    );
  }
}

/// An amber tag with a warning sign ("Past ishonch", "N ta … tekshiring").
class _CheckTag extends StatelessWidget {
  const _CheckTag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.warningSoft,
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
        border: Border.all(color: context.palette.reviewBadge.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              // Level with the first line of the text, which grows with its size.
              padding: EdgeInsets.only(top: (MediaQuery.textScalerOf(context).scale(18) - 16).clamp(0, 12) / 2),
              child: LucideIcon(LucideGlyph.triangleAlert, size: 16, color: context.palette.warning),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: context.palette.warning, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One attribute: its name (with "Past ishonch" while it is to check, or
/// "o‘zgartirildi" once changed), an optional rule under it, its choices and
/// the server's objection to the value, if any.
class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.title,
    required this.changed,
    required this.toCheck,
    required this.child,
    this.hint,
    this.error,
  });

  final String title;
  final bool changed;
  final bool toCheck;
  final Widget child;
  final String? hint;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasCards.padding, AtlasSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The name at the left and "o‘zgartirildi" at the right; with large
          // text, when both do not fit on one line, the mark goes under the name.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AtlasSpacing.xs,
            runSpacing: AtlasSpacing.xxs,
            children: [
              Wrap(
                spacing: AtlasSpacing.xs,
                runSpacing: AtlasSpacing.xxs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                    ),
                  ),
                  if (toCheck) _CheckTag(label: ConfidenceChip.label(ConfidenceLevel.low)),
                ],
              ),
              if (changed)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LucideIcon(LucideGlyph.pencil, size: 16, color: context.palette.accent),
                    const SizedBox(width: AtlasSpacing.xxs),
                    Flexible(
                      child: Text(
                        context.l10n.editChanged,
                        style: text.labelLarge?.copyWith(
                          color: context.palette.accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(hint!, style: text.bodySmall?.copyWith(color: context.palette.textSecondary)),
            ),
          const SizedBox(height: AtlasSpacing.xxs),
          child,
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xxs, bottom: AtlasSpacing.xs),
              child: Semantics(
                liveRegion: true,
                child: Text(error!, style: text.bodySmall?.copyWith(color: context.palette.error)),
              ),
            ),
        ],
      ),
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({
    required this.keyPrefix,
    required this.options,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.disabled,
    this.swatch,
  });

  final String keyPrefix;
  final List<String> options;
  final String Function(String) label;
  final Set<String> selected;
  final bool enabled;
  final void Function(String) onTap;
  final bool Function(String)? disabled;
  final Color? Function(String)? swatch;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AtlasSpacing.xs,
    children: [
      for (final o in options)
        LooklyChoicePill(
          key: Key('$keyPrefix.$o'),
          label: label(o),
          selected: selected.contains(o),
          swatch: swatch?.call(o),
          onTap: !enabled || (disabled?.call(o) ?? false) ? null : () => onTap(o),
        ),
    ],
  );
}
