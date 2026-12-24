import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/subscription/premium_offer_button.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/wardrobe_stats.dart';
import '../providers.dart';

/// "Garderob statistikasi" (docs/plan/G1.md), opened from the profile: the
/// balance score with its parts and tips, the current season, the kinds of
/// clothes and the colours. Read afresh on every opening; pull to refresh.
class WardrobeStatsScreen extends ConsumerWidget {
  const WardrobeStatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(wardrobeStatsProvider);
    void retry() => ref.invalidate(wardrobeStatsProvider);
    // Back from adding, the numbers are read again (they changed).
    Future<void> add() async {
      await context.push(AtlasRoutes.wardrobeAdd);
      if (context.mounted) ref.invalidate(wardrobeStatsProvider);
    }

    // A failed reload is the provider's error state, shown by its view; the
    // indicator only waits for the reload to end.
    Future<void> refresh() async {
      ref.invalidate(wardrobeStatsProvider);
      try {
        await ref.read(wardrobeStatsProvider.future);
      } on Object {
        return;
      }
    }

    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                title: context.l10n.profileWardrobeStats,
                backKey: const Key('stats.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: switch (stats) {
                  // A pull to refresh keeps the numbers on screen while it loads.
                  AsyncValue(:final value?, hasError: false) when value.itemCount == 0 => EmptyStateView(
                    glyph: LucideGlyph.shirt,
                    title: context.l10n.statsEmptyTitle,
                    message: context.l10n.statsEmptyMessage,
                    actionLabel: context.l10n.wardrobeAddItem,
                    actionGlyph: LucideGlyph.plus,
                    onAction: add,
                  ),
                  AsyncValue(:final value?, hasError: false) => RefreshIndicator(
                    color: context.palette.accent,
                    onRefresh: refresh,
                    child: _Body(stats: value, onAdd: add),
                  ),
                  AsyncError(error: NoNetworkFailure()) => OfflineStateView(onRetry: retry),
                  AsyncError(:final error) => ErrorStateView(
                    message: error is ApiFailure ? error.userMessage : context.l10n.statsFailed,
                    onRetry: retry,
                  ),
                  _ => const LoadingView(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.stats, required this.onAdd});
  final WardrobeStatistics stats;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final balance = stats.balance;
    const gap = SizedBox(height: AtlasCards.gap);
    return FadedEdges(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          AtlasSpacing.screen,
          AtlasSpacing.lg,
          AtlasSpacing.screen,
          AtlasSpacing.xl + bottom,
        ),
        children: [
          _BalanceCard(stats: stats),
          gap,
          // Locked (B11): the card says so; adding items would not unlock it.
          if (balance == null && !stats.balanceLocked) ...[
            LooklyPillButton(
              tapKey: const Key('stats.add'),
              label: context.l10n.wardrobeAddItem,
              glyph: LucideGlyph.plus,
              expand: true,
              onPressed: onAdd,
            ),
            gap,
          ] else if (balance != null) ...[
            _Parts(balance),
            gap,
            // A season tip comes only with a known season (wardrobe_mapping).
            if (balance.tips.isNotEmpty) ...[_Tips(tips: balance.tips, season: stats.season?.current ?? ''), gap],
          ],
          if (stats.season case final season?) ...[_Season(season), gap],
          _Categories(stats),
          if (stats.colors.isNotEmpty) ...[gap, _Colors(stats.colors)],
        ],
      ),
    );
  }
}

/// The score on the violet card (the screen's one big number), or how many
/// more clothes the score needs.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.stats});
  final WardrobeStatistics stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final balance = stats.balance;
    final muted = text.bodyMedium?.copyWith(color: context.palette.onInkMuted);
    return Container(
      key: const Key('stats.balance'),
      padding: const EdgeInsets.all(AtlasSpacing.md),
      decoration: BoxDecoration(
        gradient: context.palette.violetCard,
        borderRadius: AtlasCards.shape,
        boxShadow: context.shadows.glow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AtlasSpacing.xs,
            runSpacing: AtlasSpacing.xs,
            children: [
              Semantics(
                header: true,
                child: Text(
                  context.l10n.statsBalance,
                  style: text.titleMedium?.copyWith(color: context.palette.onAccent, fontWeight: FontWeight.w700),
                ),
              ),
              if (balance?.level case final level?)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(AtlasRadii.pill),
                  ),
                  child: Text(
                    StatsText.level(level),
                    style: text.labelLarge?.copyWith(color: context.palette.accent, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AtlasSpacing.xs),
          if (balance != null)
            Semantics(
              label: context.l10n.statsBalanceScore(balance.score),
              excludeSemantics: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${balance.score}',
                      style: text.displayMedium?.copyWith(
                        color: context.palette.onAccent,
                        fontWeight: FontWeight.w800,
                        fontSize: 56,
                        height: 1.05,
                      ),
                    ),
                    TextSpan(
                      text: ' /100',
                      style: text.titleMedium?.copyWith(color: context.palette.onInkMuted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            )
          else if (stats.balanceLocked) ...[
            // The paywall's white pill while payments are on (B11); never the
            // website's payment (store rules).
            Row(
              key: const Key('stats.premium'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: LucideIcon(LucideGlyph.gem, size: 20, color: context.palette.onAccent),
                ),
                const SizedBox(width: AtlasSpacing.xs),
                Expanded(
                  child: Text(
                    UserMessages.premiumRequired,
                    style: text.titleMedium?.copyWith(color: context.palette.onAccent, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const PremiumOfferButton(filled: false, topGap: AtlasSpacing.md),
          ] else ...[
            Text(
              context.l10n.statsNeedItems(stats.balanceMinItems),
              style: text.titleMedium?.copyWith(color: context.palette.onAccent, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: _Bar(
                    fraction: stats.itemCount / stats.balanceMinItems,
                    track: context.palette.sheen,
                    fill: context.palette.onAccent,
                  ),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Text(
                  '${stats.itemCount} / ${stats.balanceMinItems}',
                  style: text.titleSmall?.copyWith(color: context.palette.onAccent, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ],
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            '${context.l10n.statsItems(stats.itemCount)} · ${context.l10n.statsSavedOutfits(stats.savedOutfitCount)}',
            style: muted,
          ),
        ],
      ),
    );
  }
}

/// The four parts of the score, each against its most.
class _Parts extends StatelessWidget {
  const _Parts(this.balance);
  final WardrobeBalance balance;

  @override
  Widget build(BuildContext context) {
    final parts = [
      ('keyKinds', context.l10n.statsKeyKinds, balance.keyKinds, 40),
      ('seasons', context.l10n.statsSeasons, balance.seasons, 20),
      ('baseColors', context.l10n.statsBaseColors, balance.baseColors, 20),
      ('topsAndBottoms', context.l10n.statsTopsBottoms, balance.topsAndBottoms, 20),
    ];
    return _Card(
      title: context.l10n.statsBreakdown,
      children: [
        for (final (name, label, value, most) in parts)
          _MeterRow(
            key: Key('stats.part.$name'),
            label: label,
            value: '$value/$most',
            spoken: context.l10n.statsPartSpoken(label, most, value),
            fraction: value / most,
          ),
      ],
    );
  }
}

class _Tips extends StatelessWidget {
  const _Tips({required this.tips, required this.season});
  final List<StatsTip> tips;
  final String season;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Card(
      key: const Key('stats.tips'),
      title: context.l10n.statsTips,
      children: [
        for (final tip in tips)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: context.palette.accentSoft, borderRadius: AtlasRadii.control),
                  alignment: Alignment.center,
                  child: LucideIcon(LucideGlyph.lightbulb, size: 20, color: context.palette.accent),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      StatsText.tip(tip, season),
                      style: text.bodyLarge?.copyWith(color: context.palette.textPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Season extends StatelessWidget {
  const _Season(this.season);
  final SeasonReadiness season;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ready = season.missing.isEmpty;
    return _Card(
      key: const Key('stats.season'),
      title: context.l10n.statsNow(WardrobeLabels.season(season.current)),
      children: [
        Text(StatsText.fitting(season), style: text.bodyLarge?.copyWith(color: context.palette.textSecondary)),
        const SizedBox(height: AtlasSpacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LucideIcon(
              ready ? LucideGlyph.circleCheck : LucideGlyph.circleAlert,
              size: 22,
              color: ready ? context.palette.success : context.palette.warning,
            ),
            const SizedBox(width: AtlasSpacing.xs),
            Expanded(
              child: Text(
                StatsText.seasonLine(season),
                style: text.bodyLarge?.copyWith(color: context.palette.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: AtlasSpacing.xs),
      ],
    );
  }
}

/// Every category, with its count and share of the wardrobe.
class _Categories extends StatelessWidget {
  const _Categories(this.stats);
  final WardrobeStatistics stats;

  @override
  Widget build(BuildContext context) => _Card(
    title: context.l10n.statsKinds,
    children: [
      for (final c in stats.categories)
        _MeterRow(
          key: Key('stats.category.${c.category}'),
          label: WardrobeLabels.category(c.category),
          value: c.items == 0 ? '0' : '${c.items} · ${stats.shareOf(c.items)}%',
          spoken: context.l10n.statsCategorySpoken(
            WardrobeLabels.category(c.category),
            c.items,
            stats.shareOf(c.items),
          ),
          fraction: stats.shareOf(c.items) / 100,
        ),
    ],
  );
}

class _Colors extends StatelessWidget {
  const _Colors(this.colors);
  final List<ColorCount> colors;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Card(
      title: context.l10n.profileColors,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AtlasSpacing.xxs, bottom: AtlasSpacing.sm),
          child: Wrap(
            spacing: AtlasSpacing.xs,
            runSpacing: AtlasSpacing.xs,
            children: [
              for (final c in colors)
                Semantics(
                  key: Key('stats.color.${c.color}'),
                  container: true,
                  label: context.l10n.statsColorCount(WardrobeLabels.color(c.color), c.items),
                  excludeSemantics: true,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      AtlasSpacing.xs,
                      AtlasSpacing.xs,
                      AtlasSpacing.sm,
                      AtlasSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.lilac,
                      borderRadius: BorderRadius.circular(AtlasRadii.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: WardrobeLabels.swatch(c.color) ?? context.palette.textDisabled,
                            shape: BoxShape.circle,
                            border: Border.all(color: context.palette.swatchRing),
                          ),
                        ),
                        const SizedBox(width: AtlasSpacing.xs),
                        Text(
                          WardrobeLabels.color(c.color),
                          style: text.bodyMedium?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: AtlasSpacing.xs),
                        Text(
                          '${c.items}',
                          style: text.bodyMedium?.copyWith(
                            color: context.palette.textSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A label and its value on one line, a bar below; read out as one.
class _MeterRow extends StatelessWidget {
  const _MeterRow({super.key, required this.label, required this.value, required this.spoken, required this.fraction});
  final String label;
  final String value;
  final String spoken;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(label, style: text.bodyLarge?.copyWith(color: context.palette.textPrimary)),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Text(
                  value,
                  style: text.bodyLarge?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: AtlasSpacing.xs),
            _Bar(fraction: fraction, track: context.palette.accentSoft),
          ],
        ),
      ),
    );
  }
}

/// A rounded bar filled to [fraction] (0–1): violet on a lavender track by
/// default.
class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.track, this.fill});
  final double fraction;
  final Color track;
  final Color? fill;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Container(
      height: 8,
      decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(AtlasRadii.pill)),
      alignment: Alignment.centerLeft,
      child: Container(
        width: box.maxWidth * fraction.clamp(0.0, 1.0),
        decoration: BoxDecoration(
          color: fill,
          gradient: fill == null ? context.palette.violetCard : null,
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
        ),
      ),
    ),
  );
}

/// A white card with a heading.
class _Card extends StatelessWidget {
  const _Card({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LooklyCard(
    padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.md, AtlasSpacing.md, AtlasSpacing.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
          ),
        ),
        const SizedBox(height: AtlasSpacing.xs),
        ...children,
      ],
    ),
  );
}
