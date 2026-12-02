import 'dart:async';

import 'package:atlas_api/atlas_api.dart' show WardrobeItem;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/time/refresh_throttle.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../data/analysis_review.dart';
import '../providers.dart';
import 'review_panel.dart';
import 'wardrobe_labels.dart';

/// One garment (the owner's mockup `design/m5-item-detail.png`): its photo,
/// name and tags, what the AI detected (with the attributes to check), the
/// user's corrections; edit and delete at the top.
class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  bool _deleting = false;
  RefreshThrottle? _imagesThrottle; // made on first use (reads ref)

  RefreshThrottle get _images => _imagesThrottle ??= RefreshThrottle(
    interval: signedUrlRefreshInterval,
    now: ref.read(monotonicClockProvider),
    delay: ref.read(delayProvider),
  );

  @override
  void dispose() {
    _imagesThrottle?.dispose();
    super.dispose();
  }

  /// The photo's signed URL expired: reload the item, at most once per
  /// [signedUrlRefreshInterval] (a report inside it is done when it is over).
  void _refreshImage() {
    if (!mounted) return;
    unawaited(_images.run(() async => ref.invalidate(wardrobeItemProvider(widget.id)), later: _refreshImage));
  }

  /// "This is correct" for this screen visit only (never sent).
  final _acknowledged = <ItemAttribute>{};

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AtlasColors.ink.withValues(alpha: 0.4),
      builder: (_) => const _DeleteDialog(),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    final messenger = ScaffoldMessenger.of(context);
    // The container outlives this screen: the user may leave while the
    // delete runs, and the list must still drop the item when it succeeds.
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(wardrobeRepositoryProvider).delete(widget.id);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      // Already gone on the server: the outcome the user wanted.
      final gone = f is ApiHttpFailure && f.code == ApiErrorCode.notFound;
      if (!gone) {
        if (mounted) setState(() => _deleting = false);
        messenger.showSnackBar(SnackBar(content: Text(f.userMessage)));
        return;
      }
    }
    container.read(wardrobeListProvider.notifier).remove(widget.id);
    if (mounted) context.pop();
    messenger.showSnackBar(const SnackBar(content: Text('Kiyim o‘chirildi')));
  }

  @override
  Widget build(BuildContext context) {
    final item = ref.watch(wardrobeItemProvider(widget.id));
    final body = switch (item) {
      AsyncData(:final value) => _Details(
        item: value,
        acknowledged: _acknowledged,
        onAcknowledge: (a) => setState(() => _acknowledged.add(a)),
        // While the item is being deleted, it is no longer edited.
        onEdit: _deleting ? null : () => context.push(AtlasRoutes.wardrobeItemEdit(widget.id)),
        onExpired: _refreshImage,
      ),
      AsyncError(error: NoNetworkFailure()) => OfflineStateView(
        onRetry: () => ref.invalidate(wardrobeItemProvider(widget.id)),
      ),
      AsyncError(error: ApiHttpFailure(code: ApiErrorCode.notFound)) => const EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'Kiyim topilmadi',
        message: 'U o‘chirilgan bo‘lishi mumkin.',
      ),
      AsyncError(:final error) => ErrorStateView(
        message: error is ApiFailure ? error.userMessage : 'Nimadir xato ketdi. Qayta urinib ko‘ring.',
        onRetry: () => ref.invalidate(wardrobeItemProvider(widget.id)),
      ),
      _ => const LoadingView(),
    };
    // The item mockup: no title bar, round frosted buttons over the violet
    // haze (back on the left; edit and delete on the right once loaded).
    return Scaffold(
      backgroundColor: AtlasColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                // The buttons' circles line up with the content (a 44 pt circle in
                // each 48 pt target).
                padding: const EdgeInsets.fromLTRB(
                  AtlasSpacing.screen - 2,
                  AtlasSpacing.xxs,
                  AtlasSpacing.screen - 2,
                  0,
                ),
                child: Row(
                  children: [
                    RoundIconButton(
                      key: const Key('item.back'),
                      glyph: LucideGlyph.chevronLeft,
                      label: 'Orqaga',
                      // Opened on its own (nothing below it), back goes to the wardrobe.
                      onPressed: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.wardrobe),
                    ),
                    const Spacer(),
                    if (item.hasValue) ...[
                      RoundIconButton(
                        key: const Key('item.edit'),
                        glyph: LucideGlyph.pencil,
                        label: 'Tuzatish',
                        onPressed: _deleting ? null : () => context.push(AtlasRoutes.wardrobeItemEdit(widget.id)),
                      ),
                      const SizedBox(width: AtlasSpacing.xs),
                      RoundIconButton(
                        key: const Key('item.delete'),
                        glyph: LucideGlyph.trash,
                        label: 'O‘chirish',
                        color: AtlasColors.error,
                        loading: _deleting,
                        onPressed: _deleting ? null : _delete,
                      ),
                    ],
                  ],
                ),
              ),
              // Content scrolled up fades out under the buttons, never cut hard.
              Expanded(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [AtlasColors.sheenClear, AtlasColors.ink],
                    stops: [0, rect.height == 0 ? 0 : (AtlasSpacing.md / rect.height).clamp(0, 1)],
                  ).createShader(rect),
                  child: body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final image = item.primaryImage ?? item.images.firstOrNull;
    final name = WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors);
    final toReview = attributesToReview(item, acknowledged: acknowledged);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.xl + bottom),
      children: [
        if (image != null)
          // The whole garment on the cut-out colour, in a wide card.
          Container(
            decoration: const BoxDecoration(borderRadius: AtlasRadii.card, boxShadow: AtlasShadows.tile),
            child: ClipRRect(
              borderRadius: AtlasRadii.card,
              child: ColoredBox(
                color: AtlasColors.cutout,
                child: AspectRatio(
                  aspectRatio: 1.7,
                  child: Padding(
                    padding: const EdgeInsets.all(AtlasSpacing.sm),
                    child: SignedImage(
                      image: SignedImageRef(imageId: image.id, url: image.url, expiresAt: image.urlExpiresAt),
                      onExpired: onExpired,
                      fit: BoxFit.contain,
                      semanticLabel: 'Kiyim surati',
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: AtlasSpacing.md),
        Semantics(
          header: true,
          child: Text(
            name,
            key: const Key('item.name'),
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 28),
          ),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Wrap(
          spacing: AtlasSpacing.xs,
          runSpacing: AtlasSpacing.xs,
          children: [
            for (final c in item.colors)
              _Pill(label: WardrobeLabels.color(c), swatch: WardrobeLabels.swatch(c) ?? AtlasColors.skeleton),
            if (item.formality case final f?) _Pill(label: WardrobeLabels.formality(f)),
            for (final season in item.season) _Pill(label: WardrobeLabels.season(season)),
          ],
        ),
        if (toReview.isNotEmpty) ...[const SizedBox(height: AtlasSpacing.md), ReviewBanner(count: toReview.length)],
        const SizedBox(height: AtlasSpacing.lg),
        const _SectionTitle('Xususiyatlar'),
        const SizedBox(height: AtlasSpacing.sm),
        AttributeReviewList(
          item: item,
          acknowledged: acknowledged,
          onAcknowledge: onAcknowledge,
          onEdit: onEdit,
          showBanner: false,
          hideEmpty: true,
        ),
        if (item.wasCorrected) ...[
          const SizedBox(height: AtlasSpacing.lg),
          const _SectionTitle('Siz tuzatgan maydonlar'),
          const SizedBox(height: AtlasSpacing.sm),
          LooklyCard(
            opaque: true,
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
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                          ),
                        ],
                      ),
                      key: const Key('item.correction'),
                      style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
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
          ?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 20),
    ),
  );
}

/// A small rounded label under the item name (colour, formality, season).
class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.swatch});
  final String label;
  final Color? swatch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs + 2),
      decoration: BoxDecoration(
        color: AtlasColors.surface,
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
        border: Border.all(color: AtlasColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (swatch != null) ...[
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: swatch,
                shape: BoxShape.circle,
                border: Border.all(color: AtlasColors.hairline),
              ),
            ),
            const SizedBox(width: AtlasSpacing.xs),
          ],
          Flexible(child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
        ],
      ),
    );
  }
}

/// "Kiyimni o‘chirasizmi?" (the item mockup): a white rounded card, the
/// question and its consequence centred, "Bekor qilish" outlined and
/// "O‘chirish" in soft red. Pops true to delete.
class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Read as a dialog named by its question, like an AlertDialog.
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Kiyimni o‘chirasizmi?',
      child: Dialog(
        backgroundColor: AtlasColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.lg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.lg, AtlasSpacing.md, AtlasSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Kiyimni o‘chirasizmi?',
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AtlasColors.ink,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(height: AtlasSpacing.xs),
              Text(
                'Kiyim va uning rasmlari butunlay o‘chiriladi. Buni qaytarib bo‘lmaydi.',
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
              ),
              const SizedBox(height: AtlasSpacing.md),
              // Side by side when both labels fit, otherwise one under the other.
              LayoutBuilder(
                builder: (context, box) {
                  final cancel = LooklyPillButton(
                    label: 'Bekor qilish',
                    filled: false,
                    expand: true,
                    onPressed: () => Navigator.pop(context, false),
                  );
                  final delete = _DangerPill(
                    key: const Key('item.confirmDelete'),
                    label: 'O‘chirish',
                    onPressed: () => Navigator.pop(context, true),
                  );
                  if ((box.maxWidth - AtlasSpacing.xs) / 2 >= _choiceWidth(context)) {
                    return Row(
                      children: [
                        Expanded(child: cancel),
                        const SizedBox(width: AtlasSpacing.xs),
                        Expanded(child: delete),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      delete,
                      const SizedBox(height: AtlasSpacing.xs),
                      cancel,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The width each of the two choices needs with its label on one line:
  /// the wider of "Bekor qilish" (outlined pill, 20 pt sides) and
  /// "O‘chirish" (16 pt sides), at the current text size.
  static double _choiceWidth(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 16);
    double width(String s) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final cancel = width('Bekor qilish') + 2 * 20 + 1;
    final delete = width('O‘chirish') + 2 * AtlasSpacing.md + 1;
    return cancel > delete ? cancel : delete;
  }
}

/// The soft red pill of a destructive choice.
class _DangerPill extends StatelessWidget {
  const _DangerPill({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AtlasRadii.pill));
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: AtlasColors.errorSoft,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 10),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: AtlasColors.error, fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
