import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_sheet.dart';
import '../../../core/legal/providers.dart';
import '../../../core/media/item_thumbnail.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_header.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_pill_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/state_views.dart';
import '../data/analysis_review.dart';
import '../data/wardrobe_repository.dart';
import '../domain/item_search.dart';
import '../domain/wardrobe_item.dart';
import '../domain/wardrobe_upload.dart';
import '../providers.dart';
import 'item_images.dart';
import 'upload_steps.dart' show RejectReason;
import 'wardrobe_list_controller.dart';
import 'wardrobe_messages.dart';

/// The wardrobe (owner's canvas, 2026-12-30): the title with the count, the
/// search, the category filter and the clothes two to a row, each garment
/// whole on its light tile with its name and season. Photos still being
/// analysed, or whose analysis failed, come first (docs/plan/B12.md).
class WardrobeScreen extends ConsumerStatefulWidget {
  const WardrobeScreen({super.key});

  @override
  ConsumerState<WardrobeScreen> createState() => _WardrobeScreenState();
}

class _WardrobeScreenState extends ConsumerState<WardrobeScreen> {
  /// What is searched for; null while the search is closed.
  String? _query;

  /// The category open before the search.
  String _before = 'all';

  void _openSearch() {
    _before = ref.read(wardrobeListProvider).category;
    // The whole wardrobe is searched, whatever category was open.
    ref.read(wardrobeListProvider.notifier).setCategory('all');
    setState(() => _query = '');
  }

  void _closeSearch() {
    // Unless the user chose another one meanwhile.
    if (ref.read(wardrobeListProvider).category == 'all') {
      ref.read(wardrobeListProvider.notifier).setCategory(_before);
    }
    setState(() => _query = null);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(wardrobeListProvider);
    final list = ref.read(wardrobeListProvider.notifier);
    final uploads = ref.watch(uploadsProvider);
    final uploadsNotifier = ref.read(uploadsProvider.notifier);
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
      // The page scrolls the shared state views as a whole (never a scroller
      // of their own under the tab bar), centred in at least this height.
      WardrobeListState(failure: NoNetworkFailure()) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 420),
        child: OfflineStateView(onRetry: list.refresh),
      ),
      WardrobeListState(:final failure?) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 420),
        child: ErrorStateView(message: failure.userMessage, onRetry: list.refresh),
      ),
      WardrobeListState(items: []) when uploads.uploads.isEmpty => _Empty(all: s.category == 'all', onAdd: add),
      _ => null,
    };
    final query = _query ?? '';
    final searching = query.trim().isNotEmpty;
    // The uploads first (newest first), then the items; a search finds the
    // clothes only (a photo has no name yet).
    final pending = searching ? const <WardrobeUpload>[] : uploads.uploads;
    final items = searching ? s.items.where((i) => matchesItemSearch(i, query)).toList() : s.items;
    final count = pending.length + items.length;
    // The server lists the clothes in pages: the search reads them all.
    if (searching && s.hasMore) WidgetsBinding.instance.addPostFrameCallback((_) => list.loadMore());
    // An empty wardrobe, or one that could not be read, has its own message.
    final nothingFound = body == null && searching && items.isEmpty && !s.hasMore && s.status == ListStatus.ready;
    final rows = (count / columns).ceil();
    Widget tile(int i, double width) => i < pending.length
        ? _UploadTile(upload: pending[i], working: uploads.working.contains(pending[i].id), width: width)
        : _ItemTile(item: items[i - pending.length], onExpired: list.refreshUrls);

    // Back closes the search first.
    return PopScope(
      canPop: _query == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeSearch();
      },
      child: AtlasPage(
        title: context.l10n.wardrobeTitle,
        header: _query == null
            ? LooklyHeader(
                title: context.l10n.wardrobeMine,
                note: s.overview == null
                    ? null
                    : context.l10n.wardrobeCountShort('${s.overview!.count}${s.overview!.more ? '+' : ''}'),
                noteKey: const Key('wardrobe.count'),
                actions: [
                  RoundIconButton(
                    key: const Key('wardrobe.search'),
                    glyph: LucideGlyph.search,
                    label: context.l10n.wardrobeSearch,
                    onPressed: _openSearch,
                  ),
                ],
              )
            : _SearchHeader(onChanged: (q) => setState(() => _query = q), onClose: _closeSearch),
        onRefresh: () => Future.wait([list.refresh(), uploadsNotifier.refresh()]),
        slivers: [
          if (uploads.notice case final reason?)
            SliverToBoxAdapter(
              child: _RejectedNotice(reason: reason, onAddAgain: add, onDismiss: uploadsNotifier.dismissNotice),
            ),
          if (interrupted != null && !dismissed)
            SliverToBoxAdapter(
              child: _InterruptedNotice(
                onAddAgain: add,
                onDismiss: ref.read(interruptedNoticeDismissedProvider.notifier).dismiss,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
          SliverToBoxAdapter(
            child: LooklyPillRow(
              pills: [
                for (final c in wardrobeCategories)
                  LooklyPill(
                    key: Key('wardrobe.category.$c'),
                    label: WardrobeLabels.category(c),
                    selected: s.category == c,
                  ),
              ],
              onSelected: (i) => list.setCategory(wardrobeCategories[i]),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: AtlasSpacing.md)),
          if (nothingFound)
            SliverToBoxAdapter(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 320),
                child: EmptyStateView(
                  key: const Key('wardrobe.search.none'),
                  glyph: LucideGlyph.searchX,
                  title: context.l10n.wardrobeSearchNone,
                  message: context.l10n.wardrobeSearchNoneBody,
                ),
              ),
            ),
          if (body != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.lg),
              sliver: SliverToBoxAdapter(child: body),
            )
          else ...[
            if (s.refreshFailure case final failure?)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, 0),
                sliver: SliverToBoxAdapter(
                  child: RefreshFailedBanner(
                    message: failure.userMessage,
                    onRetry: () => list.refreshUrls(retry: true),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, 0),
              // Rows of equal tiles, each as tall as its content (a long name
              // at a large text size takes more lines, never cut off).
              sliver: SliverList.builder(
                itemCount: rows,
                itemBuilder: (context, row) {
                  if (row >= rows - 3) WidgetsBinding.instance.addPostFrameCallback((_) => list.loadMore());
                  // The tiles' width, for text that fits itself to it (it
                  // cannot ask under IntrinsicHeight).
                  return LayoutBuilder(
                    builder: (context, box) {
                      final width = (box.maxWidth - (columns - 1) * _gap) / columns;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AtlasSpacing.md),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var c = 0; c < columns; c++) ...[
                                if (c > 0) const SizedBox(width: _gap),
                                Expanded(
                                  child: row * columns + c < count
                                      ? tile(row * columns + c, width)
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: _Footer(state: s, onRetry: () => list.loadMore(retry: true)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Between two tiles of a row.
const double _gap = 12;

/// The search field in place of the title, with its close button.
class _SearchHeader extends StatelessWidget {
  const _SearchHeader({required this.onChanged, required this.onClose});
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.pageTop, AtlasSpacing.screen - 2, 0),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('wardrobe.search.field'),
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            maxLength: 60,
            decoration: InputDecoration(
              hintText: context.l10n.wardrobeSearch,
              counterText: '',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 12),
            ),
          ),
        ),
        const SizedBox(width: 6),
        RoundIconButton(
          key: const Key('wardrobe.search.close'),
          glyph: LucideGlyph.x,
          label: context.l10n.wardrobeSearchClose,
          onPressed: onClose,
        ),
      ],
    ),
  );
}

/// One garment: its whole photo on the light tile, its name (whole, on as
/// many lines as large text needs) and its season.
class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onExpired});
  final WardrobeItem item;
  final VoidCallback onExpired;

  @override
  Widget build(BuildContext context) {
    final thumb = itemThumbnail(item);
    final label = WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors);
    final season = WardrobeLabels.seasons(item.season);
    final spoken = season.isEmpty ? label : '$label, $season';
    final text = Theme.of(context).textTheme;
    void open() => context.push(AtlasRoutes.wardrobeItem(item.id));
    return Semantics(
      button: true,
      // The badge is read too: "…, tekshiring".
      label: needsReview(item) ? context.l10n.wardrobeCardNeedsReview(spoken) : spoken,
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        key: Key('wardrobe.item.${item.id}'),
        borderRadius: AtlasRadii.card,
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.palette.cutout,
                  borderRadius: AtlasRadii.card,
                  border: Border.all(color: context.palette.cutoutEdge),
                ),
                child: ClipRRect(
                  borderRadius: AtlasRadii.card,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (thumb == null)
                        // On the light studio tile in both looks.
                        const Center(child: LucideIcon(LucideGlyph.shirt, color: AtlasColors.textSecondary))
                      else
                        Padding(
                          padding: const EdgeInsets.all(3),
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
                                color: context.palette.reviewBadge,
                                borderRadius: BorderRadius.circular(AtlasRadii.pill),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  context.l10n.wardrobeCheck,
                                  maxLines: 1,
                                  style: text.labelSmall?.copyWith(
                                    color: context.palette.onReviewBadge,
                                    fontWeight: FontWeight.w700,
                                  ),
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
              padding: const EdgeInsets.fromLTRB(2, AtlasSpacing.xs, 2, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: text.titleMedium?.copyWith(fontSize: 15, height: 1.3)),
                  if (season.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(season, style: text.bodyMedium?.copyWith(fontSize: 13, height: 1.4)),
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

/// A photo the server accepted that is not an item yet: its picture, and
/// "Tahlil qilinmoqda…" while the analysis runs, or "Tahlil qilinmadi" with
/// "Qayta urinish" when it failed. Either can be deleted.
class _UploadTile extends ConsumerWidget {
  const _UploadTile({required this.upload, required this.working, required this.width});
  final WardrobeUpload upload;

  /// Its retry or delete is running.
  final bool working;

  /// The tile's width in the grid.
  final double width;

  static const _textPadding = 2.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uploads = ref.read(uploadsProvider.notifier);
    final failed = upload.state == UploadState.failed;
    if (failed) ref.watch(aiConsentsProvider); // known by the time the retry is tapped
    final text = Theme.of(context).textTheme;
    final image = upload.image;
    final thumb = thumbnailRef(
      imageId: image.id,
      url: image.url,
      thumbnailUrl: image.thumbnailUrl,
      expiresAt: image.urlExpiresAt,
    );
    final status = failed ? context.l10n.wardrobeAnalysisFailed : context.l10n.wardrobeAnalysing;
    final message = upload.message ?? WardrobeMessages.analysisFailed;

    Future<void> retry() async {
      if (!await ensureAiConsents(context, ref) || !context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final failure = await uploads.retry(upload.id);
      if (failure != null) messenger.showSnackBar(SnackBar(content: Text(WardrobeMessages.uploadFailed(failure))));
    }

    Future<void> delete() async {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: context.palette.scrim,
        builder: (_) => LooklyConfirmDialog(
          title: context.l10n.wardrobePhotoDeleteTitle,
          message: context.l10n.wardrobePhotoDeleteMessage,
          confirmLabel: context.l10n.commonDelete,
          confirmKey: const Key('wardrobe.upload.confirmDelete'),
          destructive: true,
        ),
      );
      if (confirmed != true || !context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final deleted = context.l10n.wardrobePhotoDeleted;
      final failure = await uploads.delete(upload.id);
      messenger.showSnackBar(SnackBar(content: Text(failure?.userMessage ?? deleted)));
    }

    return KeyedSubtree(
      key: Key('wardrobe.upload.${upload.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.palette.cutout,
                borderRadius: AtlasRadii.card,
                border: Border.all(color: context.palette.cutoutEdge),
              ),
              child: ClipRRect(
                borderRadius: AtlasRadii.card,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AtlasSpacing.xxs),
                      child: Opacity(
                        // Not an item yet: the picture stays a little faded.
                        opacity: 0.6,
                        child: SignedImage(image: thumb, onExpired: uploads.refresh, fit: BoxFit.contain),
                      ),
                    ),
                    Positioned(
                      top: AtlasSpacing.xs,
                      left: AtlasSpacing.xs,
                      child: ExcludeSemantics(
                        child: Container(
                          padding: const EdgeInsets.all(AtlasSpacing.xxs),
                          decoration: BoxDecoration(color: context.palette.surface, shape: BoxShape.circle),
                          child: LucideIcon(
                            failed ? LucideGlyph.circleAlert : LucideGlyph.sparkles,
                            size: 18,
                            color: failed ? context.palette.error : context.palette.accent,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: RoundIconButton(
                        key: Key('wardrobe.upload.delete.${upload.id}'),
                        glyph: LucideGlyph.trash,
                        label: context.l10n.wardrobePhotoDelete,
                        color: context.palette.error,
                        onPressed: working ? null : delete,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(_textPadding, AtlasSpacing.xs, _textPadding, AtlasSpacing.xxs),
            child: Semantics(
              liveRegion: true,
              label: failed ? '$status. $message' : status,
              excludeSemantics: true,
              // A narrow phone at large text: smaller type, never a split word.
              child: FittedTitle(
                status,
                key: Key('wardrobe.upload.status.${upload.id}'),
                header: false,
                width: width - 2 * _textPadding,
                style: text.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: failed ? context.palette.error : context.palette.ink,
                  fontSize: 15,
                  height: 1.2,
                ),
              ),
            ),
          ),
          if (failed) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
              child: Text(message, style: text.bodySmall?.copyWith(color: context.palette.textSecondary)),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            PillWholeWords(
              label: context.l10n.commonRetry,
              width: width,
              child: LooklyPillButton(
                tapKey: Key('wardrobe.upload.retry.${upload.id}'),
                label: context.l10n.commonRetry,
                glyph: LucideGlyph.refresh,
                filled: false,
                expand: true,
                loading: working,
                onPressed: working ? null : retry,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A photo whose analysis found no garment was removed (owner decision 2,
/// docs/plan/B12.md): said once, until closed.
class _RejectedNotice extends StatelessWidget {
  const _RejectedNotice({required this.reason, required this.onAddAgain, required this.onDismiss});
  final RejectReason reason;
  final VoidCallback onAddAgain;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.sm),
      child: LooklyNotice(
        key: const Key('wardrobe.rejected'),
        compact: true,
        liveRegion: true,
        glyph: LucideGlyph.imageOff,
        message: context.l10n.wardrobeNotAdded(WardrobeMessages.reject(reason)),
        actions: [
          LooklyNoticeAction(
            key: const Key('wardrobe.rejected.dismiss'),
            label: context.l10n.commonClose,
            glyph: LucideGlyph.x,
            onPressed: onDismiss,
          ),
          LooklyNoticeAction(
            key: const Key('wardrobe.rejected.add'),
            label: context.l10n.wardrobeRetake,
            glyph: LucideGlyph.camera,
            onPressed: onAddAgain,
          ),
        ],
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
      padding: const EdgeInsets.all(AtlasSpacing.lg),
      child: Column(
        children: [
          const IllustrationTile(
            child: Image(
              image: AssetImage('assets/illustrations/intro_photo.webp'),
              height: 220,
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(height: AtlasSpacing.md),
          Text(
            all ? context.l10n.wardrobeEmpty : context.l10n.wardrobeEmptyCategory,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 26),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            context.l10n.wardrobeEmptyBody,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            tapKey: const Key('wardrobe.emptyAdd'),
            label: context.l10n.wardrobeAddItem,
            onPressed: onAdd,
            expand: true,
          ),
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
      label: context.l10n.wardrobeLoading,
      liveRegion: true,
      child: ExcludeSemantics(
        child: Column(
          children: [
            for (var r = 0; r < 2; r++)
              Padding(
                padding: const EdgeInsets.only(bottom: AtlasSpacing.md),
                child: Row(
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      if (c > 0) const SizedBox(width: _gap),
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

class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.onRetry});
  final WardrobeListState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failure = state.loadMoreFailure;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.lg),
      child: switch (state) {
        _ when failure != null => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(failure.userMessage),
            const SizedBox(height: AtlasSpacing.xs),
            LooklyPillButton(
              key: const Key('wardrobe.loadMoreRetry'),
              label: context.l10n.commonRetry,
              glyph: LucideGlyph.refresh,
              filled: false,
              onPressed: onRetry,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.sm),
      child: LooklyNotice(
        key: const Key('wardrobe.interrupted'),
        compact: true,
        message: context.l10n.wardrobeInterrupted,
        actions: [
          LooklyNoticeAction(
            key: const Key('wardrobe.interrupted.dismiss'),
            label: context.l10n.commonClose,
            glyph: LucideGlyph.x,
            onPressed: onDismiss,
          ),
          LooklyNoticeAction(
            key: const Key('wardrobe.interrupted.add'),
            label: context.l10n.wardrobeReAdd,
            glyph: LucideGlyph.camera,
            onPressed: onAddAgain,
          ),
        ],
      ),
    );
  }
}
