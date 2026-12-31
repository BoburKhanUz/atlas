import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/wear/last_worn.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/lookly_bottom_bar.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../data/analysis_review.dart';
import '../domain/wardrobe_item.dart';
import '../providers.dart';
import 'item_delete_controller.dart';
import 'item_images.dart';
import 'review_panel.dart';

/// One garment (owner's canvas, 2026-12-30): its photo, its name and when it
/// was last worn, its four main attributes; the rest, the ones to check and
/// the user's corrections open below them. Correcting is at the top,
/// deleting under "Yana"; an outfit with it is pinned at the bottom.
class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.id, required this.onMakeOutfit});
  final String id;

  /// "Shu kiyim bilan obraz tuzish": the app opens Outfits with it.
  final VoidCallback onMakeOutfit;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  /// "This is correct" for this screen visit only (never sent).
  final _acknowledged = <ItemAttribute>{};

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.scrim,
      builder: (_) => LooklyConfirmDialog(
        title: context.l10n.itemDeleteTitle,
        message: context.l10n.itemDeleteMessage,
        confirmLabel: context.l10n.commonDelete,
        confirmKey: const Key('item.confirmDelete'),
        destructive: true,
      ),
    );
    if (confirmed != true || !mounted) return;
    // The messenger outlives this screen: the user may leave while the
    // delete runs, and still hears how it ended.
    final messenger = ScaffoldMessenger.of(context);
    final deleted = context.l10n.itemDeleted;
    final outcome = await ref.read(itemDeleteControllerProvider(widget.id).notifier).delete();
    // The page itself closes when the delete ends ([build]).
    switch (outcome) {
      case ItemDeleteState(status: ItemDeleteStatus.deleted):
        messenger.showSnackBar(SnackBar(content: Text(deleted)));
      case ItemDeleteState(status: ItemDeleteStatus.failed, :final failure?):
        messenger.showSnackBar(SnackBar(content: Text(failure.userMessage)));
      case _:
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = ref.watch(wardrobeItemProvider(widget.id));
    // Kept while the page is open (it remembers when the photo was last reloaded).
    ref.watch(itemImageRefreshProvider(widget.id));
    // Every open page of the item closes once it is deleted, also one opened
    // again while the delete ran (the page that asked shows the snackbar).
    ref.listen(itemDeleteControllerProvider(widget.id).select((s) => s.status), (previous, status) {
      if (status == ItemDeleteStatus.deleted && previous != ItemDeleteStatus.deleted && mounted) context.pop();
    });
    // While the item is being deleted (or is gone), it is no longer edited.
    final deleting = ref.watch(itemDeleteControllerProvider(widget.id).select((s) => s.busy));
    final body = switch (item) {
      // Shown once loaded, also while a reload runs and after one fails (an
      // expired photo reloads the item in the background; the photo asks
      // again later).
      AsyncValue(:final value?) => _Details(
        item: value,
        acknowledged: _acknowledged,
        onAcknowledge: (a) => setState(() => _acknowledged.add(a)),
        onEdit: deleting ? null : () => context.push(AtlasRoutes.wardrobeItemEdit(widget.id)),
        onExpired: () => ref.read(itemImageRefreshProvider(widget.id).notifier).expired(),
      ),
      AsyncError(error: NoNetworkFailure()) => OfflineStateView(
        onRetry: () => ref.invalidate(wardrobeItemProvider(widget.id)),
      ),
      AsyncError(error: ApiHttpFailure(code: ApiErrorCode.notFound)) => EmptyStateView(
        glyph: LucideGlyph.searchX,
        title: context.l10n.itemNotFound,
        message: context.l10n.itemNotFoundMessage,
      ),
      AsyncError(:final error) => ErrorStateView(
        message: error is ApiFailure ? error.userMessage : context.l10n.errorGeneric,
        onRetry: () => ref.invalidate(wardrobeItemProvider(widget.id)),
      ),
      _ => const LoadingView(),
    };
    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LooklyTopBar(
              backKey: const Key('item.back'),
              // Opened on its own (nothing below it), back goes to the wardrobe.
              onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.wardrobe),
              actions: [
                if (item.hasValue) ...[
                  RoundIconButton(
                    key: const Key('item.edit'),
                    glyph: LucideGlyph.pencil,
                    label: context.l10n.itemCorrect,
                    onPressed: deleting ? null : () => context.push(AtlasRoutes.wardrobeItemEdit(widget.id)),
                  ),
                  RoundIconButton(
                    key: const Key('item.more'),
                    glyph: LucideGlyph.ellipsis,
                    label: context.l10n.commonMore,
                    loading: deleting,
                    onPressed: deleting
                        ? null
                        : () => showActionSheet(context, [
                            SheetAction(
                              key: const Key('item.delete'),
                              glyph: LucideGlyph.trash,
                              label: context.l10n.commonDelete,
                              danger: true,
                              onTap: () {
                                if (mounted) _delete();
                              },
                            ),
                          ]),
                  ),
                ],
              ],
            ),
            Expanded(child: body),
            if (item.hasValue)
              LooklyBottomBar(
                child: LooklyPillButton(
                  key: const Key('item.makeOutfit'),
                  label: context.l10n.itemMakeOutfit,
                  glyph: LucideGlyph.sparkles,
                  expand: true,
                  onPressed: deleting ? null : widget.onMakeOutfit,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Details extends ConsumerStatefulWidget {
  const _Details({
    required this.item,
    required this.acknowledged,
    required this.onAcknowledge,
    required this.onEdit,
    required this.onExpired,
  });
  final WardrobeItem item;
  final Set<ItemAttribute> acknowledged;
  final void Function(ItemAttribute) onAcknowledge;
  final VoidCallback? onEdit;
  final VoidCallback onExpired;

  @override
  ConsumerState<_Details> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<_Details> {
  /// "Barcha xususiyatlar" is open: from the start when some are to be
  /// checked.
  late bool _all = attributesToReview(widget.item, acknowledged: widget.acknowledged).isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final _Details(:item, :acknowledged, :onAcknowledge, :onEdit, :onExpired) = widget;
    final text = Theme.of(context).textTheme;
    final cover = item.coverImage;
    final worn = cover == null ? null : ref.watch(lastWornProvider(cover.id)).value;
    final image = itemDisplayImage(item);
    final name = WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors);
    final toReview = attributesToReview(item, acknowledged: acknowledged);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 14, AtlasSpacing.screen, AtlasSpacing.md),
      children: [
        Container(
          height: 270,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: context.palette.cutout, borderRadius: AtlasCards.shape),
          child: image == null
              ? LucideIcon(LucideGlyph.shirt, size: 56, color: context.palette.swatchRing)
              : SignedImage(
                  image: image,
                  onExpired: onExpired,
                  fit: BoxFit.contain,
                  semanticLabel: context.l10n.itemPhoto,
                ),
        ),
        const SizedBox(height: AtlasSpacing.md),
        Semantics(
          header: true,
          child: Text(
            name,
            key: const Key('item.name'),
            style: text.headlineMedium?.copyWith(fontSize: 24, letterSpacing: -0.48),
          ),
        ),
        if (worn != null) ...[
          const SizedBox(height: 2),
          Text(
            context.l10n.itemLastWorn(dayMonth(worn)),
            key: const Key('item.lastWorn'),
            style: text.bodyMedium?.copyWith(fontSize: 14),
          ),
        ],
        if (toReview.isNotEmpty) ...[const SizedBox(height: AtlasSpacing.md), ReviewBanner(count: toReview.length)],
        const SizedBox(height: AtlasSpacing.md),
        _Facts([
          (context.l10n.itemColor, item.colors.map(WardrobeLabels.color).join(', ')),
          (context.l10n.wardrobeFieldSeason, WardrobeLabels.seasons(item.season)),
          (context.l10n.wardrobeFieldStyle, item.style == null ? '' : WardrobeLabels.style(item.style!)),
          (context.l10n.wardrobeFieldMaterial, item.material == null ? '' : WardrobeLabels.material(item.material!)),
        ]),
        const SizedBox(height: AtlasSpacing.sm),
        Semantics(
          button: true,
          expanded: _all,
          child: InkWell(
            key: const Key('item.all'),
            borderRadius: AtlasRadii.box,
            onTap: () => setState(() => _all = !_all),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.itemAllAttributes,
                        style: text.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    LucideIcon(
                      _all ? LucideGlyph.chevronUp : LucideGlyph.chevronDown,
                      size: 20,
                      color: context.palette.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_all) ...[
          const SizedBox(height: AtlasSpacing.xs),
          AttributeReviewList(item: item, acknowledged: acknowledged, onAcknowledge: onAcknowledge, onEdit: onEdit),
        ],
        if (_all && item.wasCorrected) ...[
          const SizedBox(height: AtlasSpacing.lg),
          _SectionTitle(context.l10n.itemCorrected),
          const SizedBox(height: AtlasSpacing.sm),
          LooklyCard(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in item.correctionLog)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xxs),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text:
                                '${WardrobeLabels.field(c.field)}: '
                                '${WardrobeLabels.correctionValue(c.field, c.from)} → ',
                          ),
                          TextSpan(
                            text: WardrobeLabels.correctionValue(c.field, c.to),
                            style: TextStyle(fontWeight: FontWeight.w800, color: context.palette.ink),
                          ),
                        ],
                      ),
                      key: const Key('item.correction'),
                      style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
    ),
  );
}

/// The four main attributes in boxes, two to a row (one under the other with
/// large text); a value the analysis did not find is a dash.
class _Facts extends StatelessWidget {
  const _Facts(this.facts);
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget box((String, String) fact) => MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: AtlasRadii.box,
          border: Border.all(color: context.palette.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fact.$1, style: text.bodyMedium?.copyWith(fontSize: 13)),
            const SizedBox(height: 2),
            Text(fact.$2.isEmpty ? '—' : fact.$2, style: text.titleMedium?.copyWith(fontSize: 15)),
          ],
        ),
      ),
    );
    if (MediaQuery.textScalerOf(context).scale(15) > 22) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, f) in facts.indexed) ...[if (i > 0) const SizedBox(height: AtlasSpacing.xs), box(f)],
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < facts.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AtlasSpacing.xs),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: box(facts[i])),
                const SizedBox(width: AtlasSpacing.xs),
                Expanded(child: box(facts[i + 1])),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
