import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/legal_document_kind.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/entitlement.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/subscription/subscription_controller.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/state_views.dart';
import '../data/store_billing.dart';
import '../domain/premium_benefits.dart';
import '../domain/purchase_flow.dart';
import '../providers.dart';
import 'premium_labels.dart';
import 'store_offers_controller.dart';

/// The Premium offer (B11, docs/plan/B11.md "What the app shows"): what
/// Premium gives (the server's Premium-only features and limits), the
/// store's own prices for the server's products, the server's trial,
/// "Xaridlarni tiklash", and the user's Premium while it runs. Never a
/// website price, link or another way to pay (store rules).
///
/// The user's Premium is read again as it opens (it may have changed since:
/// a trial ended, Premium bought on the website); nothing can be bought or
/// started until that answer is in. While payments are off, a user whose
/// Premium still runs sees it with its end date; nothing is sold.
class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  /// The plan the user picked; the yearly one until then.
  PremiumPlan _plan = PremiumPlan.yearly;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A result of an earlier visit is not this one's.
      ref.read(premiumPurchaseProvider.notifier).clearOutcome();
      unawaited(ref.read(subscriptionProvider.notifier).refresh());
    });
  }

  void _leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile);

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(subscriptionProvider);
    final e = s.entitlement;
    final paused = ref.watch(
      premiumPurchaseProvider.select((f) => f.outcome?.kind == PurchaseOutcomeKind.paymentsPaused),
    );
    // A confirmed result: a firm tap under the thumb.
    ref.listen(premiumPurchaseProvider.select((f) => f.outcome), (_, next) {
      if (next != null && next.good) HapticFeedback.mediumImpact();
    });
    final Widget body;
    if (e == null && s.status == SubscriptionStatus.failed) {
      final f = s.failure;
      body = f is NoNetworkFailure
          ? OfflineStateView(onRetry: ref.read(subscriptionProvider.notifier).refresh)
          : ErrorStateView(
              message: f?.userMessage ?? context.l10n.commonLoadFailed,
              onRetry: ref.read(subscriptionProvider.notifier).refresh,
            );
    } else if (e == null) {
      body = const LoadingView(items: 2);
    } else if (!e.paymentsEnabled && !e.isPremium && !paused) {
      // The owner switched payments off meanwhile: nothing is sold. (A user
      // the store just charged keeps reading what happens to the purchase.)
      body = EmptyStateView(
        key: const Key('paywall.notOnSale'),
        glyph: LucideGlyph.gem,
        title: context.l10n.paywallNotOnSaleTitle,
        message: context.l10n.paywallNotOnSaleMessage,
        actionLabel: context.l10n.commonClose,
        actionGlyph: LucideGlyph.x,
        onAction: _leave,
      );
    } else {
      body = _Offer(
        entitlement: e,
        // The answer read as the paywall opened is not in yet.
        reading: s.status == SubscriptionStatus.loading,
        plan: _plan,
        onPlan: (p) => setState(() => _plan = p),
      );
    }
    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(title: context.l10n.paywallTitle, backKey: const Key('paywall.back'), onBack: _leave),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _Offer extends ConsumerWidget {
  const _Offer({required this.entitlement, required this.reading, required this.plan, required this.onPlan});
  final Entitlement entitlement;
  final bool reading;
  final PremiumPlan plan;
  final ValueChanged<PremiumPlan> onPlan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entitlement;
    final flow = ref.watch(premiumPurchaseProvider);
    final purchase = ref.read(premiumPurchaseProvider.notifier);
    final now = ref.watch(premiumClockProvider)();
    final store = ref.watch(storeBillingProvider).platform;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final text = Theme.of(context).textTheme;
    const gap = SizedBox(height: AtlasCards.gap);

    final offers = e.canBuy ? ref.watch(storeOffersProvider) : null;
    final chosen = offers?.of(plan) ?? offers?.offers.firstOrNull;
    final buying = flow.step == PurchaseStep.buying || flow.step == PurchaseStep.verifying;
    final benefits = premiumBenefits(e, colorProfile: ref.watch(featureSwitchesProvider.select((f) => f.colorProfile)));
    final trialLabel = PremiumLabels.trial(e);
    // Restoring needs payments on (the server takes no purchase otherwise).
    final restorable = store != null && e.paymentsEnabled;

    return FadedEdges(
      child: ListView(
        key: const Key('paywall.list'),
        padding: EdgeInsets.fromLTRB(
          AtlasSpacing.screen,
          AtlasSpacing.lg,
          AtlasSpacing.screen,
          AtlasSpacing.xl + bottom,
        ),
        children: [
          _Hero(state: PremiumLabels.state(e, now), renews: e.isPremium && e.autoRenew),
          if (benefits.isNotEmpty) ...[gap, _Benefits(benefits)],
          if (offers != null) ...[
            const SizedBox(height: AtlasSpacing.lg),
            _Plans(offers: offers, chosen: chosen?.plan, onPlan: flow.busy ? null : onPlan),
          ],
          if (flow.outcome case final outcome?) ...[
            gap,
            _Outcome(
              outcome: outcome,
              onResend: flow.canResend && !flow.busy && outcome.kind == PurchaseOutcomeKind.notSent
                  ? purchase.resend
                  : null,
            ),
          ],
          const SizedBox(height: AtlasSpacing.lg),
          if (offers != null)
            LooklyPillButton(
              tapKey: const Key('paywall.buy'),
              label: context.l10n.paywallBuy,
              glyph: LucideGlyph.gem,
              large: true,
              expand: true,
              loading: buying,
              onPressed: chosen != null && offers.status == StoreOffersStatus.ready && !flow.busy && !reading
                  ? () => purchase.buy(chosen)
                  : null,
            ),
          if (e.trialAvailable && e.paymentsEnabled) ...[
            const SizedBox(height: AtlasSpacing.sm),
            PillWholeWords(
              label: trialLabel,
              child: LooklyPillButton(
                tapKey: const Key('paywall.trial'),
                label: trialLabel,
                glyph: LucideGlyph.sparkles,
                filled: false,
                expand: true,
                loading: flow.step == PurchaseStep.startingTrial,
                onPressed: flow.busy || reading ? null : purchase.startTrial,
              ),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              context.l10n.paywallTrialNote,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
            ),
          ],
          if (restorable) ...[
            const SizedBox(height: AtlasSpacing.sm),
            _TextLink(
              key: const Key('paywall.restore'),
              label: context.l10n.paywallRestore,
              loading: flow.step == PurchaseStep.restoring,
              onPressed: flow.busy ? null : purchase.restore,
            ),
          ],
          if (offers != null && store != null) ...[
            const SizedBox(height: AtlasSpacing.md),
            Text(
              switch (store) {
                StorePlatform.googlePlay => context.l10n.paywallFinePrintGoogle,
                StorePlatform.appStore => context.l10n.paywallFinePrintApple,
              },
              key: const Key('paywall.finePrint'),
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
            ),
          ],
          const SizedBox(height: AtlasSpacing.xs),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AtlasSpacing.md,
            children: [
              for (final kind in const [LegalDocumentKind.terms, LegalDocumentKind.privacy])
                _TextLink(
                  key: Key('paywall.${kind.name}'),
                  label: kind.label,
                  small: true,
                  onPressed: () => context.push(AtlasRoutes.legal(kind)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The violet card on top: the gem, the name, what it is, and the user's
/// Premium while it runs.
class _Hero extends StatelessWidget {
  const _Hero({required this.state, required this.renews});
  final String? state;
  final bool renews;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final onAccent = context.palette.onAccent;
    return DecoratedBox(
      key: const Key('paywall.hero'),
      decoration: BoxDecoration(
        gradient: context.palette.violetCard,
        borderRadius: AtlasCards.shape,
        boxShadow: context.shadows.glow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AtlasSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: context.palette.sheen, shape: BoxShape.circle),
              child: Padding(
                padding: const EdgeInsets.all(AtlasSpacing.sm),
                child: LucideIcon(LucideGlyph.gem, size: 28, color: onAccent),
              ),
            ),
            const SizedBox(height: AtlasSpacing.md),
            Semantics(
              header: true,
              child: Text(
                context.l10n.paywallTitle,
                style: text.headlineSmall?.copyWith(color: onAccent, fontWeight: FontWeight.w800, fontSize: 26),
              ),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            Text(context.l10n.paywallLead, style: text.bodyLarge?.copyWith(color: onAccent)),
            if (state case final state?) ...[
              const SizedBox(height: AtlasSpacing.md),
              DecoratedBox(
                key: const Key('paywall.state'),
                decoration: BoxDecoration(
                  color: context.palette.sheen,
                  borderRadius: const BorderRadius.all(Radius.circular(AtlasCards.inner)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AtlasSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LucideIcon(LucideGlyph.circleCheck, size: 22, color: onAccent),
                      const SizedBox(width: AtlasSpacing.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state,
                              style: text.titleMedium?.copyWith(color: onAccent, fontWeight: FontWeight.w700),
                            ),
                            if (renews)
                              Text(context.l10n.paywallStateRenews, style: text.bodySmall?.copyWith(color: onAccent)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What Premium gives: its features, then its higher daily AI limits.
class _Benefits extends StatelessWidget {
  const _Benefits(this.benefits);
  final List<PremiumBenefit> benefits;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: const Key('paywall.benefits'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              context.l10n.paywallBenefitsTitle,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
            ),
          ),
          for (final b in benefits)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.sm),
              child: switch (b) {
                FeatureBenefit(:final feature) => _BenefitRow(
                  key: Key('paywall.feature.${feature.name}'),
                  glyph: PremiumLabels.featureGlyph(feature),
                  title: PremiumLabels.feature(feature),
                  detail: PremiumLabels.featureHint(b),
                ),
                LimitBenefit(:final kind) => _BenefitRow(
                  key: Key('paywall.limit.${kind.name}'),
                  glyph: PremiumLabels.aiGlyph(kind),
                  title: PremiumLabels.ai(kind),
                  detail: PremiumLabels.limit(b),
                ),
              },
            ),
        ],
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({super.key, required this.glyph, required this.title, required this.detail});
  final LucideGlyph glyph;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: context.palette.accentSoft,
              borderRadius: const BorderRadius.all(Radius.circular(AtlasRadii.md)),
            ),
            child: Center(child: LucideIcon(glyph, size: 20, color: context.palette.accent)),
          ),
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
                ),
                Text(detail, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The monthly and yearly plans with the store's prices: one is chosen.
class _Plans extends StatelessWidget {
  const _Plans({required this.offers, required this.chosen, required this.onPlan});
  final StoreOffersState offers;
  final PremiumPlan? chosen;

  /// Null while a purchase runs.
  final ValueChanged<PremiumPlan>? onPlan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      key: const Key('paywall.plans'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            context.l10n.paywallPlansTitle,
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
          ),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        switch (offers.status) {
          StoreOffersStatus.loading => Semantics(
            label: context.l10n.commonLoading,
            liveRegion: true,
            child: const Column(
              children: [
                Skeleton(height: 72, radius: AtlasCards.inner),
                SizedBox(height: AtlasSpacing.xs),
                Skeleton(height: 72, radius: AtlasCards.inner),
              ],
            ),
          ),
          StoreOffersStatus.ready => Column(
            children: [
              for (final (i, o) in offers.offers.indexed) ...[
                if (i > 0) const SizedBox(height: AtlasSpacing.xs),
                _PlanCard(offer: o, selected: o.plan == chosen, onTap: onPlan == null ? null : () => onPlan!(o.plan)),
              ],
            ],
          ),
          StoreOffersStatus.unavailable => LooklyNotice(
            key: const Key('paywall.storeUnavailable'),
            message: context.l10n.paywallStoreUnavailable,
            glyph: LucideGlyph.info,
          ),
          StoreOffersStatus.failed => Consumer(
            builder: (context, ref, _) => LooklyNotice(
              key: const Key('paywall.pricesFailed'),
              message: context.l10n.paywallPricesFailed,
              liveRegion: true,
              actions: [
                LooklyNoticeAction(
                  key: const Key('paywall.pricesRetry'),
                  label: context.l10n.commonRetry,
                  glyph: LucideGlyph.refresh,
                  onPressed: ref.read(storeOffersProvider.notifier).retry,
                ),
              ],
            ),
          ),
        },
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.offer, required this.selected, required this.onTap});
  final StoreOffer offer;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = switch (offer.plan) {
      PremiumPlan.yearly => context.l10n.paywallPlanYearly,
      _ => context.l10n.paywallPlanMonthly,
    };
    final price = switch (offer.plan) {
      PremiumPlan.yearly => context.l10n.paywallPerYear(offer.price),
      _ => context.l10n.paywallPerMonth(offer.price),
    };
    const radius = BorderRadius.all(Radius.circular(AtlasCards.inner));
    return Semantics(
      key: Key('paywall.plan.${offer.plan.name}'),
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: onTap != null,
      label: '$name, $price',
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      excludeSemantics: true,
      child: Material(
        color: selected ? context.palette.accentSoft : context.palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? context.palette.accent : context.palette.hairline, width: 2),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap == null || selected
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
              child: Row(
                children: [
                  _Radio(selected: selected),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                        ),
                        Text(
                          price,
                          style: text.bodyLarge?.copyWith(
                            color: selected ? context.palette.accentStrong : context.palette.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? context.palette.accent : null,
        border: Border.all(color: selected ? context.palette.accent : context.palette.textSecondary, width: 2),
      ),
      child: selected ? Center(child: LucideIcon(LucideGlyph.check, size: 16, color: context.palette.onAccent)) : null,
    );
  }
}

/// The last flow's result, announced: green for Premium gained, amber for
/// anything else (with "Qayta yuborish" for a purchase the server did not
/// get).
class _Outcome extends StatelessWidget {
  const _Outcome({required this.outcome, required this.onResend});
  final PurchaseOutcome outcome;
  final VoidCallback? onResend;

  @override
  Widget build(BuildContext context) {
    final message = PremiumLabels.outcome(outcome);
    if (!outcome.good) {
      return LooklyNotice(
        key: const Key('paywall.outcome'),
        message: message,
        liveRegion: true,
        glyph: switch (outcome.kind) {
          PurchaseOutcomeKind.pending || PurchaseOutcomeKind.paymentsPaused => LucideGlyph.clock,
          PurchaseOutcomeKind.cancelled || PurchaseOutcomeKind.nothingToRestore => LucideGlyph.info,
          _ => LucideGlyph.circleAlert,
        },
        actions: [
          if (onResend != null)
            LooklyNoticeAction(
              key: const Key('paywall.resend'),
              label: context.l10n.purchaseResend,
              glyph: LucideGlyph.refresh,
              onPressed: onResend,
            ),
        ],
      );
    }
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        key: const Key('paywall.outcome'),
        decoration: BoxDecoration(color: context.palette.successSoft, borderRadius: AtlasRadii.card),
        child: Padding(
          padding: const EdgeInsets.all(AtlasSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LucideIcon(LucideGlyph.circleCheck, size: 22, color: context.palette.success),
              const SizedBox(width: AtlasSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: context.palette.success, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A violet text button, 48 pt tall ("Xaridlarni tiklash", the documents).
class _TextLink extends StatelessWidget {
  const _TextLink({super.key, required this.label, required this.onPressed, this.loading = false, this.small = false});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = (small ? text.bodyMedium : text.titleMedium)?.copyWith(
      fontWeight: FontWeight.w700,
      color: context.palette.accent,
    );
    return Semantics(
      button: true,
      enabled: onPressed != null && !loading,
      label: label,
      value: loading ? context.l10n.commonBusy : null,
      onTap: loading ? null : onPressed,
      excludeSemantics: true,
      child: TextButton(
        onPressed: loading ? null : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: context.palette.accent,
          minimumSize: const Size(kAtlasMinTouchTarget, kAtlasMinTouchTarget),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.accent),
              ),
              const SizedBox(width: AtlasSpacing.xs),
            ],
            Flexible(
              child: Text(label, textAlign: TextAlign.center, style: style),
            ),
          ],
        ),
      ),
    );
  }
}
