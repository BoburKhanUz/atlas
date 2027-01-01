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
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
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
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.pageTop, AtlasSpacing.screen - 2, 0),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: RoundIconButton(
                  key: const Key('paywall.back'),
                  glyph: LucideGlyph.x,
                  label: context.l10n.commonClose,
                  onPressed: _leave,
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// What Premium gives and, pinned under it, the plans and the ways to start.
/// On a small phone or at a large text size the two scroll as one page.
class _Offer extends ConsumerWidget {
  const _Offer({required this.entitlement, required this.reading, required this.plan, required this.onPlan});
  final Entitlement entitlement;
  final bool reading;
  final PremiumPlan plan;
  final ValueChanged<PremiumPlan> onPlan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final e = entitlement;
    final flow = ref.watch(premiumPurchaseProvider);
    final purchase = ref.read(premiumPurchaseProvider.notifier);
    final now = ref.watch(premiumClockProvider)();
    final store = ref.watch(storeBillingProvider).platform;
    final text = Theme.of(context).textTheme;
    final p = context.palette;

    final offers = e.canBuy ? ref.watch(storeOffersProvider) : null;
    final chosen = offers?.of(plan) ?? offers?.offers.firstOrNull;
    final buying = flow.step == PurchaseStep.buying || flow.step == PurchaseStep.verifying;
    final benefits = premiumBenefits(
      e,
      colorProfile: ref.watch(featureSwitchesProvider.select((f) => f.colorProfile)),
      buyingAdvisor: ref.watch(featureSwitchesProvider.select((f) => f.buyingAdvisor)),
    );
    final trial = e.trialAvailable && e.paymentsEnabled;
    final state = PremiumLabels.state(e, now);
    // Restoring needs payments on (the server takes no purchase otherwise).
    final restorable = store != null && e.paymentsEnabled;

    final title = state != null
        ? l.paywallTitle
        : !trial
        ? l.paywallLead
        : switch (e.trialDays) {
            final days? => l.paywallTrialTitle(days),
            null => l.paywallTrialTitlePlain,
          };

    final gains = <Widget>[
      Semantics(
        header: true,
        child: Text(
          title,
          key: const Key('paywall.title'),
          style: text.headlineMedium?.copyWith(fontSize: 26, height: 1.2, letterSpacing: -0.52),
        ),
      ),
      if (state != null) ...[const SizedBox(height: AtlasSpacing.sm), _State(state: state, renews: e.autoRenew)],
      const SizedBox(height: 18),
      for (final (i, b) in benefits.indexed) ...[
        if (i > 0) const SizedBox(height: AtlasSpacing.sm),
        switch (b) {
          FeatureBenefit(:final feature) => _Gain(
            key: Key('paywall.feature.${feature.name}'),
            glyph: PremiumLabels.featureGlyph(feature),
            title: PremiumLabels.feature(feature),
            detail: PremiumLabels.featureHint(b),
          ),
          LimitBenefit(:final kind) => _Gain(
            key: Key('paywall.limit.${kind.name}'),
            glyph: PremiumLabels.aiGlyph(kind),
            title: PremiumLabels.limit(b),
            detail: PremiumLabels.limitHint(b),
          ),
        },
      ],
      const SizedBox(height: AtlasSpacing.lg),
      if (restorable)
        _TextLink(
          key: const Key('paywall.restore'),
          label: l.paywallRestore,
          loading: flow.step == PurchaseStep.restoring,
          onPressed: flow.busy ? null : purchase.restore,
        ),
      if (offers != null && store != null) ...[
        const SizedBox(height: AtlasSpacing.xs),
        Text(
          switch (store) {
            StorePlatform.googlePlay => l.paywallFinePrintGoogle,
            StorePlatform.appStore => l.paywallFinePrintApple,
          },
          key: const Key('paywall.finePrint'),
          style: text.bodySmall?.copyWith(fontSize: 13, height: 1.45, color: p.textSecondary),
        ),
      ],
      const SizedBox(height: AtlasSpacing.xs),
      Wrap(
        spacing: AtlasSpacing.md,
        children: [
          for (final kind in const [LegalDocumentKind.terms, LegalDocumentKind.privacy])
            _TextLink(
              key: Key('paywall.${kind.name}'),
              label: kind.label,
              onPressed: () => context.push(AtlasRoutes.legal(kind)),
            ),
        ],
      ),
    ];

    final buy = offers == null
        ? null
        : LooklyPillButton(
            tapKey: const Key('paywall.buy'),
            label: switch (chosen?.plan) {
              PremiumPlan.yearly => l.paywallBuyYearly,
              PremiumPlan.monthly => l.paywallBuyMonthly,
              _ => l.paywallBuy,
            },
            filled: !trial,
            expand: true,
            loading: buying,
            onPressed: chosen != null && offers.status == StoreOffersStatus.ready && !flow.busy && !reading
                ? () => purchase.buy(chosen)
                : null,
          );
    final trialLabel = PremiumLabels.trial(e);
    final start = <Widget>[
      if (offers != null) _Plans(offers: offers, chosen: chosen?.plan, onPlan: flow.busy ? null : onPlan),
      if (flow.outcome case final outcome?)
        _Outcome(
          outcome: outcome,
          onResend: flow.canResend && !flow.busy && outcome.kind == PurchaseOutcomeKind.notSent
              ? purchase.resend
              : null,
        ),
      if (trial) ...[
        PillWholeWords(
          label: trialLabel,
          child: LooklyPillButton(
            tapKey: const Key('paywall.trial'),
            label: trialLabel,
            expand: true,
            loading: flow.step == PurchaseStep.startingTrial,
            onPressed: flow.busy || reading ? null : purchase.startTrial,
          ),
        ),
        Text(
          l.paywallTrialNote,
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(fontSize: 13, height: 1.4, color: p.textSecondary),
        ),
      ],
      ?buy,
    ];

    final bottom = MediaQuery.paddingOf(context).bottom;
    final sheet = start.isEmpty
        ? null
        : Container(
            key: const Key('paywall.sheet'),
            padding: EdgeInsets.fromLTRB(
              AtlasSpacing.screen,
              AtlasSpacing.md,
              AtlasSpacing.screen,
              AtlasSpacing.md + bottom,
            ),
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, w) in start.indexed) ...[if (i > 0) const SizedBox(height: AtlasSpacing.sm), w],
              ],
            ),
          );
    const sides = EdgeInsets.symmetric(horizontal: AtlasSpacing.screen);
    final large = MediaQuery.textScalerOf(context).scale(10) > 13 || MediaQuery.sizeOf(context).height < 700;
    if (sheet == null || large) {
      return ListView(
        key: const Key('paywall.list'),
        padding: EdgeInsets.only(top: 14, bottom: sheet == null ? AtlasSpacing.lg + bottom : 0),
        children: [
          for (final w in gains) Padding(padding: sides, child: w),
          ?sheet,
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: FadedEdges(
            child: ListView(
              key: const Key('paywall.list'),
              padding: sides.copyWith(top: 14, bottom: AtlasSpacing.lg),
              children: gains,
            ),
          ),
        ),
        sheet,
      ],
    );
  }
}

/// The user's Premium while it runs.
class _State extends StatelessWidget {
  const _State({required this.state, required this.renews});
  final String state;
  final bool renews;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return Row(
      key: const Key('paywall.state'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LucideIcon(LucideGlyph.circleCheck, size: 22, color: p.success),
        const SizedBox(width: AtlasSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state,
                style: text.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink),
              ),
              if (renews)
                Text(
                  context.l10n.paywallStateRenews,
                  style: text.bodySmall?.copyWith(fontSize: 13, color: p.textSecondary),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One thing Premium gives, against what there is without it.
class _Gain extends StatelessWidget {
  const _Gain({super.key, required this.glyph, required this.title, required this.detail});
  final LucideGlyph glyph;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return MergeSemantics(
      child: Row(
        children: [
          LucideIcon(glyph, size: 22, color: p.accent),
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: text.titleMedium?.copyWith(
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                if (detail case final detail?)
                  Text(detail, style: text.bodySmall?.copyWith(fontSize: 13, height: 1.4, color: p.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The plans with the store's own prices, side by side: one is chosen.
class _Plans extends StatelessWidget {
  const _Plans({required this.offers, required this.chosen, required this.onPlan});
  final StoreOffersState offers;
  final PremiumPlan? chosen;

  /// Null while a purchase runs.
  final ValueChanged<PremiumPlan>? onPlan;

  @override
  Widget build(BuildContext context) {
    Widget beside(List<Widget> cards) => MediaQuery.textScalerOf(context).scale(10) > 13
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(height: 10), c],
            ],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: c)],
              ],
            ),
          );
    return KeyedSubtree(
      key: const Key('paywall.plans'),
      child: switch (offers.status) {
        StoreOffersStatus.loading => Semantics(
          label: context.l10n.commonLoading,
          liveRegion: true,
          child: beside(const [Skeleton(height: 96, radius: 18), Skeleton(height: 96, radius: 18)]),
        ),
        StoreOffersStatus.ready => beside([
          // The yearly plan first, as it is the one proposed.
          for (final o in [...offers.offers]..sort((a, b) => b.plan.index - a.plan.index))
            _PlanCard(offer: o, selected: o.plan == chosen, onTap: onPlan == null ? null : () => onPlan!(o.plan)),
        ]),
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
    final l = context.l10n;
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final yearly = offer.plan == PremiumPlan.yearly;
    final name = yearly ? l.paywallPlanYearly : l.paywallPlanMonthly;
    final every = yearly ? l.paywallEveryYear : l.paywallEveryMonth;
    const radius = BorderRadius.all(Radius.circular(18));
    void pick() {
      HapticFeedback.selectionClick();
      onTap!();
    }

    return Semantics(
      key: Key('paywall.plan.${offer.plan.name}'),
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: onTap != null,
      label: '$name, ${offer.price}, $every',
      onTap: onTap == null ? null : pick,
      excludeSemantics: true,
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: selected ? p.accent : p.surface, width: 2),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap == null || selected ? null : pick,
          child: Padding(
            // The 2 pt outline is part of the card's 14 + 2.
            padding: const EdgeInsets.all(AtlasSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: text.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink),
                ),
                const SizedBox(height: 3),
                // The store's price stays on one line.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    offer.price,
                    maxLines: 1,
                    style: text.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
                  ),
                ),
                const SizedBox(height: 3),
                Text(every, style: text.bodySmall?.copyWith(fontSize: 13, height: 1.35, color: p.textSecondary)),
              ],
            ),
          ),
        ),
      ),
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
  const _TextLink({super.key, required this.label, required this.onPressed, this.loading = false});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = text.bodyMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: context.palette.accent);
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
          alignment: AlignmentDirectional.centerStart,
          padding: EdgeInsets.zero,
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
