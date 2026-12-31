import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_sheet.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/premium_offer_button.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';
import 'buying_labels.dart';
import 'buying_parts.dart';
import 'check_controller.dart';
import 'check_result_view.dart';

/// One purchase check (owner's canvas, 2026-12-30): waiting for its
/// analysis, its verdict, or why there is none. Pops with where to take
/// another photo from when this one was not clear.
class CheckScreen extends ConsumerStatefulWidget {
  const CheckScreen({
    super.key,
    required this.id,
    required this.onOpenItem,
    required this.onBought,
    required this.clothesAnalysing,
  });
  final String id;

  /// Opens a wardrobe item.
  final void Function(String itemId) onOpenItem;

  /// The garment became the wardrobe item: the wardrobe is read again. Also
  /// called when the page was left before the answer.
  final VoidCallback onBought;

  /// Whether photos added to the wardrobe are still being analysed. Asked
  /// also after the page is left.
  final bool Function() clothesAnalysing;

  @override
  ConsumerState<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends ConsumerState<CheckScreen> {
  /// Why the last action was refused, shown over the buttons.
  ApiFailure? _refused;

  CheckController get _check => ref.read(checkProvider(widget.id).notifier);

  /// Opened on its own (a link, nothing below it), it leads to the checks.
  void _leave([PhotoSource? again]) {
    if (context.canPop()) {
      context.pop(again);
    } else {
      context.go(AtlasRoutes.check);
    }
  }

  Future<void> _run(Future<ApiFailure?> Function() action) async {
    setState(() => _refused = null);
    final f = await action();
    if (mounted && f != null) setState(() => _refused = f);
  }

  /// The page can be left before the answer: the wardrobe shows the garment
  /// all the same, and a refusal is said on the page the user is on.
  Future<void> _buy() async {
    final check = _check;
    final page = widget;
    final route = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.of(context);
    bool open() => mounted && (route?.isActive ?? true);
    setState(() => _refused = null);
    final f = await check.addToWardrobe((itemId) {
      page.onBought();
      if (!open()) return;
      page.onOpenItem(itemId);
      // Its page now says the garment is in the wardrobe.
      unawaited(check.refresh());
    });
    if (f == null) return;
    if (open()) {
      setState(() => _refused = f);
    } else if (f is! SessionEndedFailure && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(BuyingLabels.failure(f))));
    }
  }

  Future<void> _retry() async {
    if (await ensureAiConsents(context, ref) && mounted) await _run(_check.retry);
  }

  /// Clothes are added on another page, which leads back here; the result
  /// changes as their photos are analysed.
  Future<void> _addClothes() async {
    final added = await context.push<bool>(AtlasRoutes.wardrobeAdd, extra: true);
    if (!mounted) return;
    setState(() => _refused = null);
    added == true ? _check.clothesAdded(analysing: widget.clothesAnalysing) : unawaited(_check.refresh());
  }

  void _more() => unawaited(
    showActionSheet(context, [
      SheetAction(
        key: const Key('check.delete'),
        glyph: LucideGlyph.trash,
        label: context.l10n.commonDelete,
        danger: true,
        onTap: () => unawaited(_delete()),
      ),
    ]),
  );

  Future<void> _delete() async {
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.scrim,
      builder: (_) => LooklyConfirmDialog(
        title: context.l10n.buyingDeleteTitle,
        message: context.l10n.buyingDeleteBody,
        confirmLabel: context.l10n.commonDelete,
        confirmKey: const Key('check.confirmDelete'),
        destructive: true,
      ),
    );
    if (confirmed == true && mounted) await _run(_check.delete);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = ref.watch(checkProvider(widget.id));
    ref.listen(checkProvider(widget.id).select((s) => s.deleted), (_, deleted) {
      if (deleted) _leave();
    });
    final check = s.check;
    final deleting = s.working == CheckAction.delete;
    Widget top({bool more = false}) => LooklyTopBar(
      backKey: const Key('check.back'),
      onBack: _leave,
      actions: [
        if (more)
          RoundIconButton(
            key: const Key('check.more'),
            glyph: LucideGlyph.ellipsis,
            label: l.commonMore,
            loading: deleting,
            onPressed: s.working == null ? _more : null,
          ),
      ],
    );

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: switch (check) {
        _ when s.deleted => Scaffold(backgroundColor: context.palette.background),
        null => _notRead(s, top()),
        PurchaseCheck(state: CheckState.ready, :final garment?, :final result?) => _ready(
          s,
          check,
          garment,
          result,
          top(more: true),
        ),
        PurchaseCheck(state: CheckState.failed) => BuyingPage(
          key: const Key('check.failed'),
          top: top(more: true),
          gap: 20,
          actions: [
            ?_refusal(),
            BuyingButton(
              key: const Key('check.retry'),
              label: l.commonRetry,
              glyph: LucideGlyph.refresh,
              loading: s.working == CheckAction.retry,
              onPressed: s.working == null ? _retry : null,
            ),
          ],
          children: [
            BigPhoto(_photo(check)),
            const SizedBox(height: 20),
            BuyingTitle(l.buyingStateFailed),
            const SizedBox(height: 6),
            BuyingText(check.message ?? l.analysisFailed),
            const SizedBox(height: AtlasSpacing.xs),
            BuyingText(l.buyingRetryCost, size: 14),
          ],
        ),
        PurchaseCheck(state: CheckState.rejected) => _notClear(check, top()),
        _ => BuyingPage(
          key: const Key('check.waiting'),
          top: top(),
          gap: 20,
          actions: [
            ?_refusal(),
            BuyingButton(
              key: const Key('check.cancel'),
              label: l.commonCancel,
              filled: false,
              loading: deleting,
              onPressed: s.working == null ? () => unawaited(_run(_check.delete)) : null,
            ),
          ],
          children: waitingContent(context, photo: _photo(check), sending: false),
        ),
      },
    );
  }

  /// The photo just sent is still on the phone: no wait for the server's.
  Widget _photo(PurchaseCheck check) => switch (_sentPhoto()) {
    final photo? => photo,
    null => GarmentPicture(
      check.pictures.display,
      onExpired: _check.pictureExpired,
      semanticLabel: context.l10n.buyingPhoto,
    ),
  };

  Widget? _sentPhoto() {
    if (!ref.exists(newCheckProvider)) return null;
    final sent = ref.watch(newCheckProvider);
    final photo = sent.photo;
    return sent.sentId == widget.id && photo != null ? LocalPhoto(photo) : null;
  }

  Widget? _refusal() {
    final f = _refused;
    if (f == null) return null;
    final premium =
        f is ApiHttpFailure && (f.code == ApiErrorCode.premiumRequired || f.code == ApiErrorCode.wardrobeLimitReached);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LooklyNotice(
          key: const Key('check.refused'),
          message: BuyingLabels.failure(f),
          liveRegion: true,
          compact: true,
          actions: [
            if (f is ApiHttpFailure && f.code == ApiErrorCode.wardrobeTooSmall)
              LooklyNoticeAction(
                key: const Key('check.addClothes'),
                label: context.l10n.wardrobeAddItem,
                glyph: LucideGlyph.plus,
                onPressed: () => unawaited(_addClothes()),
              ),
          ],
        ),
        if (premium) const PremiumOfferButton(topGap: AtlasSpacing.xs),
      ],
    );
  }

  Widget _notRead(CheckViewState s, Widget top) {
    // Just sent: the waiting page goes on without a break.
    final photo = _sentPhoto();
    final failure = s.failure;
    if (failure == null && photo != null) {
      return BuyingPage(
        key: const Key('check.waiting'),
        top: top,
        gap: 20,
        actions: [
          BuyingButton(
            key: const Key('check.cancel'),
            label: context.l10n.commonCancel,
            filled: false,
            onPressed: s.working == null ? () => unawaited(_run(_check.delete)) : null,
          ),
        ],
        children: waitingContent(context, photo: photo, sending: false),
      );
    }
    final gone = failure is ApiHttpFailure && failure.code == ApiErrorCode.notFound;
    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            Expanded(
              child: switch (failure) {
                null => const LoadingView(items: 1),
                _ => ErrorStateView(
                  message: gone ? context.l10n.buyingGone : failure.userMessage,
                  onRetry: gone ? null : () => unawaited(_check.refresh()),
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _notClear(PurchaseCheck check, Widget top) {
    final l = context.l10n;
    final on = ref.watch(buyingOnProvider);
    // Another photo takes another of the day's checks.
    final left = ref.watch(recentChecksProvider.select((s) => s.value?.remainingToday));
    final refused = check.imageRefused;
    return BuyingPage(
      key: const Key('check.notClear'),
      top: top,
      gap: 18,
      actions: [
        if (on) ...[
          BuyingButton(
            key: const Key('check.again.camera'),
            label: l.buyingRetake,
            glyph: LucideGlyph.camera,
            onPressed: left == 0 ? null : () => _leave(PhotoSource.camera),
          ),
          BuyingButton(
            key: const Key('check.again.gallery'),
            label: l.addGallery,
            glyph: LucideGlyph.image,
            filled: false,
            onPressed: left == 0 ? null : () => _leave(PhotoSource.gallery),
          ),
          if (left == 0) const ChecksLeft(0, key: Key('check.left')),
        ],
      ],
      children: [
        GarmentGround(
          height: largeText(context) ? 200 : 270,
          radius: 28,
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
          child: _photo(check),
        ),
        const SizedBox(height: 18),
        Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BuyingTitle(refused ? l.buyingStateFailed : l.buyingUnclearTitle),
              const SizedBox(height: 6),
              BuyingText(refused ? check.message ?? l.analysisFailed : l.buyingUnclearBody),
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final (glyph, tip) in [
          (LucideGlyph.shirt, l.buyingTipOne),
          (LucideGlyph.sun, l.buyingTipLight),
          (LucideGlyph.crop, l.buyingTipCrop),
        ])
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                LucideIcon(glyph, size: 22, color: context.palette.accent),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Text(
                    tip,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _ready(CheckViewState s, PurchaseCheck check, CheckedGarment garment, CheckResult result, Widget top) {
    final l = context.l10n;
    final free = s.working == null;
    final adding = s.working == CheckAction.add;
    final on = ref.watch(buyingOnProvider);
    final added = check.addedItemId;
    // The first thing the outfit lacks, when the verdict is about that.
    final lacks = result.level == VerdictLevel.think ? result.missing.firstOrNull : null;
    final another = result.level == VerdictLevel.skip && on;
    Widget bought({required bool main}) => BuyingButton(
      key: const Key('check.bought'),
      label: l.buyingBought,
      glyph: main ? LucideGlyph.plus : null,
      filled: main,
      loading: adding,
      onPressed: free ? () => unawaited(_buy()) : null,
    );
    return BuyingPage(
      key: const Key('check.result'),
      top: top,
      gap: 18,
      actions: [
        ?_refusal(),
        if (added != null)
          BuyingButton(
            key: const Key('check.inWardrobe'),
            label: l.buyingInWardrobe,
            glyph: LucideGlyph.shirt,
            onPressed: () => widget.onOpenItem(added),
          )
        else if (lacks != null) ...[
          BuyingButton(
            key: const Key('check.addKind'),
            label: l.buyingAddKind(lacks.name),
            glyph: LucideGlyph.plus,
            onPressed: free ? _addClothes : null,
          ),
          bought(main: false),
        ] else if (another) ...[
          BuyingButton(
            key: const Key('check.another'),
            label: l.buyingAnother,
            glyph: LucideGlyph.camera,
            onPressed: _leave,
          ),
          bought(main: false),
        ] else
          bought(main: true),
      ],
      children: [
        CheckResultView(
          check: check,
          garment: garment,
          result: result,
          onPictureExpired: _check.pictureExpired,
          onCorrect: added == null && free ? () => unawaited(context.push(AtlasRoutes.checkEdit(widget.id))) : null,
        ),
      ],
    );
  }
}
