import 'package:atlas_api/atlas_api.dart' show WardrobeItem;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/state_views.dart';
import '../data/analysis_review.dart';
import '../data/wardrobe_repository.dart';
import '../providers.dart';
import 'wardrobe_labels.dart';
import 'wardrobe_list_controller.dart';

/// The wardrobe in the M5 style (Home's approved look): a header card with
/// the count, the category filter, the clothes two to a row on cut-out
/// tiles (each garment whole), and an add button above the tab bar.
class WardrobeScreen extends ConsumerWidget {
  const WardrobeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(wardrobeListProvider);
    final list = ref.read(wardrobeListProvider.notifier);
    final interrupted = ref.watch(interruptedUploadProvider).value;
    final dismissed = ref.watch(interruptedNoticeDismissedProvider);
    // An upload of an earlier run may have reached the server: show the
    // server's list (the source of truth) when the notice appears.
    ref.listen(interruptedUploadProvider, (previous, next) {
      if (previous?.value == null && next.value != null) list.refresh();
    });
    void add() => context.push(AtlasRoutes.wardrobeAdd);
    // Two garments to a row on a phone, three on a tablet.
    final columns = MediaQuery.sizeOf(context).width >= 600 ? 3 : 2;

    final Widget? body = switch (s) {
      WardrobeListState(status: ListStatus.loading) => _LoadingGrid(columns: columns),
      // The shared state views fill a box of their own height.
      WardrobeListState(failure: NoNetworkFailure()) => SizedBox(
        height: 420,
        child: OfflineStateView(onRetry: list.refresh),
      ),
      WardrobeListState(:final failure?) => SizedBox(
        height: 420,
        child: ErrorStateView(message: failure.userMessage, onRetry: list.refresh),
      ),
      WardrobeListState(items: []) => _Empty(all: s.category == 'all', onAdd: add),
      _ => null,
    };
    final rows = (s.items.length / columns).ceil();

    return AtlasPage(
      title: 'Garderob',
      backdrop: AtlasColors.homeBackdrop,
      header: _Header(state: s),
      onRefresh: list.refresh,
      // On a narrow phone or with large text, only the camera icon in a round
      // button, so it never covers a row of clothes (screen readers still hear
      // "Kiyim qo‘shish").
      floatingActionButton: _VioletPill(
        tapKey: const Key('wardrobe.add'),
        label: 'Qo‘shish',
        semanticLabel: 'Kiyim qo‘shish',
        icon: Icons.add_a_photo_outlined,
        iconOnly: MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(10) > 13,
        onPressed: add,
      ),
      slivers: [
        if (interrupted != null && !dismissed)
          SliverToBoxAdapter(
            child: _InterruptedNotice(
              onAddAgain: add,
              onDismiss: ref.read(interruptedNoticeDismissedProvider.notifier).dismiss,
            ),
          ),
        SliverToBoxAdapter(
          child: _CategoryChips(selected: s.category, onSelected: list.setCategory),
        ),
        if (body != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.sm, AtlasSpacing.screen, 0),
            sliver: SliverToBoxAdapter(child: body),
          )
        else ...[
          if (s.refreshFailure case final failure?)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.sm, AtlasSpacing.screen, 0),
              sliver: SliverToBoxAdapter(
                child: RefreshFailedBanner(message: failure.userMessage, onRetry: () => list.refreshUrls(retry: true)),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.sm, AtlasSpacing.screen, 0),
            // Rows of equal tiles, each as tall as its content (a long name
            // at a large text size gets a second line, never cut off).
            sliver: SliverList.builder(
              itemCount: rows,
              itemBuilder: (context, row) {
                if (row >= rows - 3) WidgetsBinding.instance.addPostFrameCallback((_) => list.loadMore());
                return Padding(
                  padding: const EdgeInsets.only(bottom: AtlasCards.gap),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < columns; c++) ...[
                          if (c > 0) const SizedBox(width: AtlasCards.gap),
                          Expanded(
                            child: row * columns + c < s.items.length
                                ? _ItemTile(item: s.items[row * columns + c], onExpired: list.refreshUrls)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: _Footer(state: s, onRetry: () => list.loadMore(retry: true)),
          ),
        ],
      ],
    );
  }
}

/// "Garderobim" and how many clothes the whole wardrobe has.
class _Header extends StatelessWidget {
  const _Header({required this.state});
  final WardrobeListState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final overview = state.overview;
    final count = overview == null ? null : '${overview.count}${overview.more ? '+' : ''} ta kiyim';
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, AtlasSpacing.sm),
      child: LooklyCard(
        padding: const EdgeInsets.fromLTRB(20, AtlasSpacing.sm, 20, AtlasSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // One line: it shrinks rather than breaks at a large text size.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Garderobim',
                maxLines: 1,
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AtlasColors.ink,
                  fontSize: 26,
                  height: 1.15,
                ),
              ),
            ),
            if (count != null)
              Text(
                count,
                key: const Key('wardrobe.count'),
                style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary, fontSize: 15, height: 1.3),
              ),
          ],
        ),
      ),
    );
  }
}

/// The filter: one pill per category, as wide as its label (never cut), in a
/// row that scrolls sideways and fades out at its end to show there is more.
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.selected, required this.onSelected});
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    // The pill looks compact (as in the mockup); the area that takes the tap
    // around it is the full 48 pt a finger needs.
    final pillHeight = 14 + scaler.scale(22);
    final rowHeight = pillHeight < 48 ? 48.0 : pillHeight;
    return SizedBox(
      height: rowHeight,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          colors: [AtlasColors.ink, AtlasColors.ink, AtlasColors.sheenClear],
          stops: [0, 0.92, 1],
        ).createShader(rect),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
          itemCount: wardrobeCategories.length,
          separatorBuilder: (_, _) => const SizedBox(width: AtlasSpacing.xxs),
          itemBuilder: (context, i) {
            final c = wardrobeCategories[i];
            final on = selected == c;
            final pill = DecoratedBox(
              decoration: BoxDecoration(
                gradient: on ? AtlasColors.violetCard : null,
                color: on ? null : AtlasColors.surface.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(AtlasRadii.pill),
                border: Border.all(color: on ? AtlasColors.accentBright : AtlasColors.surface, width: 1.5),
                boxShadow: on ? AtlasShadows.lift : AtlasShadows.tile,
              ),
              child: SizedBox(
                height: pillHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      WardrobeLabels.category(c),
                      maxLines: 1,
                      style: text.labelLarge?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: on ? AtlasColors.onAccent : AtlasColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            );
            // One node per pill that keeps the tap (excludeSemantics drops the
            // InkWell's own action, so it is given here).
            return Semantics(
              button: true,
              selected: on,
              label: WardrobeLabels.category(c),
              onTap: () => onSelected(c),
              excludeSemantics: true,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: Key('wardrobe.category.$c'),
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelected(c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
                    child: SizedBox(
                      height: rowHeight,
                      child: Center(widthFactor: 1, child: pill),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One garment: its whole photo on the cut-out colour, its name (two lines
/// at most) and its colours.
class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onExpired});
  final WardrobeItem item;
  final VoidCallback onExpired;

  @override
  Widget build(BuildContext context) {
    final thumb = thumbnailOf(item);
    final label = WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors);
    final swatches = [for (final c in item.colors.take(3)) ?WardrobeLabels.swatch(c)];
    final text = Theme.of(context).textTheme;
    void open() => context.push(AtlasRoutes.wardrobeItem(item.id));
    return Semantics(
      button: true,
      // The badge is read too: "…, tekshiring".
      label: needsReview(item) ? '$label, tekshiring' : label,
      onTap: open,
      excludeSemantics: true,
      child: LooklyCard(
        key: Key('wardrobe.item.${item.id}'),
        padding: const EdgeInsets.all(AtlasSpacing.xs),
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Wider than tall, as in the mockup: the whole garment fits.
            AspectRatio(
              aspectRatio: 1.3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AtlasColors.cutout,
                  borderRadius: BorderRadius.circular(AtlasCards.inner),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AtlasCards.inner),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (thumb == null)
                        const Icon(Icons.checkroom_outlined, color: AtlasColors.textSecondary)
                      else
                        Padding(
                          padding: const EdgeInsets.all(AtlasSpacing.xxs),
                          child: SignedImage(image: thumb, onExpired: onExpired, fit: BoxFit.contain),
                        ),
                      if (needsReview(item))
                        Positioned(
                          left: AtlasSpacing.xs,
                          top: AtlasSpacing.xs,
                          right: AtlasSpacing.xs,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Container(
                              key: Key('wardrobe.review.${item.id}'),
                              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs, vertical: 3),
                              decoration: BoxDecoration(
                                color: AtlasColors.reviewBadge,
                                borderRadius: BorderRadius.circular(AtlasRadii.pill),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Tekshiring',
                                  maxLines: 1,
                                  style: text.labelSmall?.copyWith(color: AtlasColors.ink, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.xxs, AtlasSpacing.xs, AtlasSpacing.xxs, AtlasSpacing.xxs),
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AtlasColors.ink,
                  fontSize: 15,
                  height: 1.2,
                ),
              ),
            ),
            if (swatches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(AtlasSpacing.xxs, 2, AtlasSpacing.xxs, AtlasSpacing.xxs),
                child: Row(
                  children: [
                    for (final c in swatches)
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(right: AtlasSpacing.xxs),
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(color: AtlasColors.hairline),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// No clothes yet (or none in this category): the approved photo
/// illustration and the way to add the first one.
class _Empty extends StatelessWidget {
  const _Empty({required this.all, required this.onAdd});
  final bool all;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: const Key('wardrobe.empty'),
      opaque: true,
      padding: const EdgeInsets.all(AtlasSpacing.lg),
      child: Column(
        children: [
          Image.asset('assets/illustrations/intro_photo.webp', height: 220, excludeFromSemantics: true),
          const SizedBox(height: AtlasSpacing.md),
          Text(
            all ? 'Garderob bo‘sh' : 'Bu toifada kiyim yo‘q',
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 26),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            'Kiyimingizni suratga oling — Lookly uni tahlil qilib, garderobingizga qo‘shadi.',
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
          ),
          const SizedBox(height: AtlasSpacing.lg),
          _VioletPill(label: 'Kiyim qo‘shish', onPressed: onAdd, expand: true),
        ],
      ),
    );
  }
}

/// Loading: the grid's shape in skeletons.
class _LoadingGrid extends StatelessWidget {
  const _LoadingGrid({required this.columns});
  final int columns;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Yuklanmoqda',
      liveRegion: true,
      child: ExcludeSemantics(
        child: Column(
          children: [
            for (var r = 0; r < 2; r++)
              Padding(
                padding: const EdgeInsets.only(bottom: AtlasCards.gap),
                child: Row(
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      if (c > 0) const SizedBox(width: AtlasCards.gap),
                      const Expanded(
                        child: AspectRatio(
                          aspectRatio: 0.9, // about a real tile's shape: nothing jumps on load
                          child: Skeleton(radius: AtlasCards.radius),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The violet gradient pill of the mockups: "Qo‘shish" above the tab bar,
/// and the full-width "Kiyim qo‘shish" of the empty wardrobe.
class _VioletPill extends StatelessWidget {
  const _VioletPill({
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = false,
    this.tapKey,
    this.semanticLabel,
    this.iconOnly = false,
  });
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool expand;
  final Key? tapKey;

  /// What a screen reader says, when it differs from [label].
  final String? semanticLabel;

  /// Just the icon, in a 56 pt circle (the label is still read aloud).
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      onTap: onPressed,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AtlasColors.violetCard,
          borderRadius: BorderRadius.all(Radius.circular(AtlasRadii.pill)),
          boxShadow: AtlasShadows.lift,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: tapKey,
            borderRadius: const BorderRadius.all(Radius.circular(AtlasRadii.pill)),
            onTap: onPressed,
            child: iconOnly && icon != null
                ? SizedBox.square(dimension: 56, child: Icon(icon, color: AtlasColors.onAccent, size: 24))
                : ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Row(
                        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (icon != null) ...[
                            Icon(icon, color: AtlasColors.onAccent, size: 22),
                            const SizedBox(width: AtlasSpacing.xs),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: text.titleMedium?.copyWith(
                                color: AtlasColors.onAccent,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.onRetry});
  final WardrobeListState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failure = state.loadMoreFailure;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, 96),
      child: switch (state) {
        _ when failure != null => Row(
          children: [
            Expanded(child: Text(failure.userMessage)),
            TextButton(
              key: const Key('wardrobe.loadMoreRetry'),
              onPressed: onRetry,
              child: const Text('Qayta urinish'),
            ),
          ],
        ),
        WardrobeListState(status: ListStatus.loadingMore || ListStatus.refreshing) => const Skeleton(height: 120),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

/// After a restart: an upload of an earlier run did not finish. Its bytes
/// are gone (never stored), so it cannot continue by itself.
class _InterruptedNotice extends StatelessWidget {
  const _InterruptedNotice({required this.onAddAgain, required this.onDismiss});
  final VoidCallback onAddAgain;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('wardrobe.interrupted'),
      margin: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.sm),
      padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasCards.padding, AtlasSpacing.xs, AtlasSpacing.xxs),
      decoration: BoxDecoration(
        color: AtlasColors.warningSoft,
        borderRadius: BorderRadius.circular(AtlasCards.inner),
        border: Border.all(color: AtlasColors.surface, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Oldingi yuklash yakunlanmay qoldi. Garderob yangilandi: kiyim ro‘yxatda bo‘lmasa, '
            'o‘sha rasmni qayta qo‘shing — takror qo‘shilmaydi.',
            style: TextStyle(color: AtlasColors.warning),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                key: const Key('wardrobe.interrupted.dismiss'),
                onPressed: onDismiss,
                child: const Text('Yopish'),
              ),
              TextButton(
                key: const Key('wardrobe.interrupted.add'),
                onPressed: onAddAgain,
                child: const Text('Rasmni qayta qo‘shish'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
