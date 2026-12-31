import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_sheet.dart';
import '../../../core/legal/providers.dart';
import '../../../core/media/garment_rejection.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/premium_offer_button.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/purchase_check.dart';
import '../providers.dart';
import 'buying_labels.dart';
import 'buying_parts.dart';
import 'new_check_controller.dart';

/// "Olishga arziydimi?" (owner's canvas, 2026-12-30): one photo of a garment
/// from a shop, taken or picked, and the checks of the last week. The photo
/// is sent at once; the page shows it meanwhile, then opens its check.
class BuyingScreen extends ConsumerWidget {
  const BuyingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(newCheckProvider);
    final c = ref.read(newCheckProvider.notifier);
    ref.watch(aiConsentsProvider); // known by the time a source is tapped
    // Kept while a photo is sent and its check is open, when no part of the
    // page shows the list.
    ref.listen(recentChecksProvider, (_, _) {});
    ref.listen(newCheckProvider.select((s) => s.sentId), (_, id) {
      if (id != null) unawaited(_open(context, ref, id, sent: true));
    });
    final photo = s.photo;
    // Opened on its own (a link, nothing below it), back leads to Home.
    void leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.home);
    // Back while the photo is prepared or sent stops that first.
    final stays = photo != null || s.phase == NewCheckPhase.failed;
    void back() {
      if (s.busy) return c.cancel();
      if (stays) return c.reset();
      leave();
    }

    final top = LooklyTopBar(backKey: const Key('buying.back'), onBack: back);
    return PopScope(
      canPop: !stays && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: switch (s.phase) {
        NewCheckPhase.kept => BuyingPage(
          key: const Key('buying.kept'),
          top: top,
          gap: 20,
          actions: [
            _SendKept(onSend: () => unawaited(_consented(context, ref, c.sendKept))),
            BuyingButton(
              key: const Key('buying.otherPhoto'),
              label: context.l10n.buyingOtherPhoto,
              filled: false,
              onPressed: c.reset,
            ),
          ],
          children: [
            BigPhoto(LocalPhoto(photo!)),
            const SizedBox(height: 20),
            BuyingTitle(context.l10n.buyingKeptTitle),
            const SizedBox(height: 6),
            BuyingText(context.l10n.buyingKeptBody),
          ],
        ),
        NewCheckPhase.failed => BuyingPage(
          key: const Key('buying.failed'),
          top: top,
          gap: 20,
          actions: [
            BuyingButton(
              key: const Key('buying.resend'),
              label: context.l10n.buyingResend,
              glyph: LucideGlyph.refresh,
              onPressed: () => unawaited(_consented(context, ref, c.resend)),
            ),
            BuyingButton(
              key: const Key('buying.otherPhoto'),
              label: context.l10n.buyingOtherPhoto,
              filled: false,
              onPressed: c.reset,
            ),
          ],
          children: [
            BigPhoto(LocalPhoto(photo!)),
            const SizedBox(height: 20),
            BuyingTitle(context.l10n.buyingSendFailed),
            const SizedBox(height: 6),
            Semantics(liveRegion: true, child: BuyingText(BuyingLabels.failure(s.failure!))),
          ],
        ),
        _ when photo != null => BuyingPage(
          key: const Key('buying.sending'),
          top: top,
          gap: 20,
          actions: [
            BuyingButton(
              key: const Key('buying.cancel'),
              label: context.l10n.commonCancel,
              filled: false,
              onPressed: s.busy ? c.cancel : null,
            ),
          ],
          children: waitingContent(context, photo: LocalPhoto(photo), sending: s.phase != NewCheckPhase.sent),
        ),
        _ => BuyingPage(
          key: const Key('buying.start'),
          top: top,
          gap: 14,
          children: [
            _Start(state: s, onPick: (source) => unawaited(_pick(context, ref, source))),
            _Recent(onOpen: (id) => unawaited(_open(context, ref, id))),
          ],
        ),
      },
    );
  }

  /// The photo goes to the AI service: the consents come before it is taken
  /// or sent.
  static Future<void> _consented(BuildContext context, WidgetRef ref, Future<void> Function() action) async {
    if (await ensureAiConsents(context, ref) && context.mounted) await action();
  }

  static Future<void> _pick(BuildContext context, WidgetRef ref, PhotoSource source) async {
    if (ref.read(recentChecksProvider).value?.remainingToday == 0) return; // the page says so
    await _consented(context, ref, () => ref.read(newCheckProvider.notifier).pick(source));
  }

  /// Opens a check; back here, the list is read again. The page of a photo
  /// that was not clear returns where to take another one from.
  static Future<void> _open(BuildContext context, WidgetRef ref, String id, {bool sent = false}) async {
    final again = await context.push<PhotoSource>(AtlasRoutes.checkItem(id), extra: sent);
    if (!context.mounted) return;
    ref.read(newCheckProvider.notifier).reset();
    unawaited(ref.read(recentChecksProvider.notifier).refresh());
    if (again != null) await _pick(context, ref, again);
  }
}

/// "Tekshirishga yuborish" for the photo that was found, or why it cannot be
/// sent now.
class _SendKept extends ConsumerWidget {
  const _SendKept({required this.onSend});
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(buyingOnProvider)) return const _Off();
    if (ref.watch(buyingLockedProvider)) return const _Locked();
    final left = ref.watch(recentChecksProvider.select((s) => s.value?.remainingToday));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BuyingButton(
          key: const Key('buying.send'),
          label: context.l10n.buyingSend,
          onPressed: left == 0 ? null : onSend,
        ),
        if (left != null) ChecksLeft(left, key: const Key('buying.left')),
      ],
    );
  }
}

/// The owner switched the check off.
class _Off extends StatelessWidget {
  const _Off();

  @override
  Widget build(BuildContext context) =>
      LooklyNotice(key: const Key('buying.off'), message: context.l10n.errorFeatureDisabled, glyph: LucideGlyph.info);
}

/// The check is Premium-only for the user.
class _Locked extends StatelessWidget {
  const _Locked();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LooklyNotice(key: const Key('buying.locked'), message: context.l10n.errorPremiumRequired, glyph: LucideGlyph.gem),
      const PremiumOfferButton(topGap: AtlasSpacing.xs),
    ],
  );
}

/// The title, the picture and the two ways to give a photo, or why none can
/// be given now.
class _Start extends ConsumerWidget {
  const _Start({required this.state, required this.onPick});
  final NewCheckState state;
  final void Function(PhotoSource) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final left = ref.watch(recentChecksProvider.select((s) => s.value?.remainingToday));
    final on = ref.watch(buyingOnProvider);
    final code = switch (state.failure) {
      final ApiHttpFailure f => f.code,
      _ => null,
    };
    final locked = on && (ref.watch(buyingLockedProvider) || code == ApiErrorCode.premiumRequired);
    final refused = switch (state) {
      NewCheckState(:final reject?) when code != ApiErrorCode.aiQuotaExceeded => garmentRejection(
        reject,
        source: state.deniedSource,
        failure: state.failure,
      ),
      NewCheckState(:final failure?) => BuyingLabels.failure(failure, remaining: left),
      _ => null,
    };
    final usedUp = left == 0;
    final ready = !state.busy && !usedUp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BuyingTitle(l.buyingTitle, size: 28),
        const SizedBox(height: 6),
        BuyingText(l.buyingIntro),
        const SizedBox(height: 14),
        ExcludeSemantics(
          child: Container(
            height: 186,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              // The illustration's own ground is white in both themes.
              color: AtlasColors.surface,
              borderRadius: AtlasCards.shape,
              border: Border.all(color: context.palette.hairline),
            ),
            child: Image.asset('assets/illustrations/intro_photo.webp', fit: BoxFit.contain),
          ),
        ),
        const SizedBox(height: 14),
        if (!on)
          const _Off()
        else if (locked)
          const _Locked()
        else ...[
          // Used up: the line under the buttons says it.
          if (refused != null && !(usedUp && code == ApiErrorCode.aiQuotaExceeded)) ...[
            LooklyNotice(
              key: const Key('buying.refused'),
              message: refused,
              liveRegion: true,
              actions: [
                if (code == ApiErrorCode.wardrobeTooSmall)
                  LooklyNoticeAction(
                    key: const Key('buying.addClothes'),
                    label: l.wardrobeAddItem,
                    glyph: LucideGlyph.plus,
                    onPressed: () => unawaited(_addClothes(context, ref)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          BuyingButton(
            key: const Key('buying.camera'),
            label: l.buyingCamera,
            glyph: LucideGlyph.camera,
            onPressed: ready ? () => onPick(PhotoSource.camera) : null,
          ),
          const SizedBox(height: AtlasSpacing.xs),
          BuyingButton(
            key: const Key('buying.gallery'),
            label: l.addGallery,
            glyph: LucideGlyph.image,
            filled: false,
            onPressed: ready ? () => onPick(PhotoSource.gallery) : null,
          ),
          if (left != null) ChecksLeft(left, key: const Key('buying.left')),
        ],
      ],
    );
  }

  /// Back with clothes added, the refusal no longer stands.
  static Future<void> _addClothes(BuildContext context, WidgetRef ref) async {
    final added = await context.push<bool>(AtlasRoutes.wardrobeAdd, extra: true);
    if (added == true && context.mounted) ref.read(newCheckProvider.notifier).reset();
  }
}

/// "Oxirgi tekshiruvlar": nothing until there is one.
class _Recent extends ConsumerWidget {
  const _Recent({required this.onOpen});
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final recent = ref.watch(recentChecksProvider);
    final checks = recent.value?.checks ?? const [];
    if (checks.isEmpty) {
      if (!recent.hasError || recent.isLoading) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: LooklyNotice(
          key: const Key('buying.recent.failed'),
          message: l.buyingRecentFailed,
          actions: [
            LooklyNoticeAction(
              key: const Key('buying.recent.retry'),
              label: l.commonRetry,
              glyph: LucideGlyph.refresh,
              onPressed: () => ref.invalidate(recentChecksProvider),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AtlasSpacing.xs,
            children: [BuyingHeading(l.buyingRecent), BuyingText(l.buyingRecentKept, size: 13)],
          ),
          for (final (i, c) in checks.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: context.palette.hairline),
            _RecentRow(
              check: c,
              now: ref.read(buyingClockProvider)(),
              onTap: () => onOpen(c.id),
              onPictureExpired: ref.read(recentChecksProvider.notifier).pictureExpired,
            ),
          ],
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.check, required this.now, required this.onTap, required this.onPictureExpired});
  final CheckSummary check;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onPictureExpired;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final when = BuyingLabels.when(check.createdAt, now);
    final level = check.level;
    final (label, glyph, colors) = switch (check.state) {
      CheckState.ready when level != null => (
        check.levelLabel ?? '',
        switch (level) {
          VerdictLevel.worthIt => LucideGlyph.check,
          VerdictLevel.think => LucideGlyph.circleHelp,
          VerdictLevel.skip => LucideGlyph.x,
        },
        verdictColors(context, level),
      ),
      CheckState.failed => (l.buyingStateFailed, LucideGlyph.circleAlert, (p.warning, p.warningSoft)),
      CheckState.rejected => (l.buyingStateUnclear, LucideGlyph.circleAlert, (p.warning, p.warningSoft)),
      _ => (l.buyingStateAnalysing, null, (p.accent, p.accentSoft)),
    };
    final name = switch (check.name) {
      final n? => BuyingLabels.name(n),
      null => null,
    };
    final (color, ground) = colors;
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(15)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (glyph == null)
            Turning(size: 15, color: color, stroke: 2.6)
          else
            LucideIcon(glyph, size: 15, color: color, stroke: 2.6),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label, style: text.labelLarge?.copyWith(fontSize: 13, height: 1.3, color: color)),
          ),
        ],
      ),
    );
    final below = largeText(context);
    return Semantics(
      button: true,
      label: [?name, when, label].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: Key('buying.recent.${check.id}'),
        borderRadius: AtlasRadii.box,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              GarmentGround(
                width: 56,
                height: 60,
                radius: 14,
                padding: const EdgeInsets.all(5),
                child: GarmentPicture(check.picture, onExpired: onPictureExpired),
              ),
              const SizedBox(width: AtlasSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (name != null)
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(fontSize: 15, height: 1.35),
                      ),
                    if (name != null) const SizedBox(height: 2),
                    BuyingText(when, size: 13),
                    if (below) ...[const SizedBox(height: AtlasSpacing.xxs), pill],
                  ],
                ),
              ),
              if (!below) ...[const SizedBox(width: AtlasSpacing.sm), pill],
            ],
          ),
        ),
      ),
    );
  }
}
