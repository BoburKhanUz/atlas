import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart' show HapticFeedback;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/outfit_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/weather/presentation/weather_strip.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_header_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_pill_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/outfit.dart';
import '../domain/outfit_title.dart';
import '../providers.dart';
import 'calendar_view.dart';
import 'candidate_card.dart';
import 'generate_controller.dart';
import 'outfit_images.dart';
import 'outfit_list_controller.dart';

/// Obrazlar (the M5 mockups): candidates for today, the saved outfits, the
/// recent ones and the calendar (G3), switched by a glass segmented control.
class OutfitsScreen extends ConsumerWidget {
  const OutfitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(outfitsTabProvider);
    return AtlasPage(
      title: context.l10n.outfitsTitle,
      backdrop: context.palette.homeBackdrop,
      header: LooklyHeaderCard(title: context.l10n.outfitsTitle),
      onRefresh: switch (tab) {
        OutfitsTab.suggest => null,
        OutfitsTab.saved => () => ref.read(outfitListProvider(true).notifier).refresh(),
        OutfitsTab.recent => () => ref.read(outfitListProvider(false).notifier).refresh(),
        OutfitsTab.calendar => () => ref.read(calendarControllerProvider.notifier).refresh(),
      },
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xxs, AtlasSpacing.screen, 0),
          sliver: SliverToBoxAdapter(
            child: _TabSwitch(
              key: const Key('outfits.tabs'),
              selected: tab,
              onSelected: ref.read(outfitsTabProvider.notifier).show,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AtlasSpacing.md)),
        switch (tab) {
          OutfitsTab.suggest => const _Suggestions(),
          OutfitsTab.saved => const _OutfitList(savedOnly: true),
          OutfitsTab.recent => const _OutfitList(savedOnly: false),
          OutfitsTab.calendar => const CalendarTab(),
        },
        const SliverToBoxAdapter(child: SizedBox(height: AtlasSpacing.xl)),
      ],
    );
  }
}

Map<OutfitsTab, String> _tabLabels(AppLocalizations l) => {
  OutfitsTab.suggest: l.outfitsTabSuggest,
  OutfitsTab.saved: l.outfitsTabSaved,
  OutfitsTab.recent: l.outfitsTabRecent,
  OutfitsTab.calendar: l.outfitsTabCalendar,
};

/// The four sections as segments on a frosted pill; the chosen one violet.
/// In one row while the labels fit at 85 % of their size or more; else in
/// two rows of two (a narrow phone, large text), so a label is never tiny.
/// Each segment is a 48 pt (or taller, with large text) tab a screen reader
/// reads as selected or not.
class _TabSwitch extends StatelessWidget {
  const _TabSwitch({super.key, required this.selected, required this.onSelected});
  final OutfitsTab selected;
  final ValueChanged<OutfitsTab> onSelected;

  /// Below this the labels would shrink too far for one row.
  static const _smallest = 0.85;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final height = math.max(48.0, 18 + scaler.scale(22));
    final tabs = OutfitsTab.values;
    final base = text.titleMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 15);
    return LayoutBuilder(
      builder: (context, box) {
        // One size for every label: the longest one decides how far they
        // shrink (never cut, never one smaller than the others).
        final longest = _tabLabels(context.l10n).values
            .map(
              (l) => (TextPainter(
                text: TextSpan(text: l, style: base),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout()),
            )
            .map((p) {
              final w = p.width;
              p.dispose();
              return w;
            })
            .reduce(math.max);
        double fit(int perRow) => ((box.maxWidth - 6 - (perRow - 1)) / perRow - 2 * AtlasSpacing.xs) / longest;
        final perRow = fit(tabs.length) >= _smallest ? tabs.length : 2;
        final style = base?.copyWith(fontSize: 15 * math.min(1.0, fit(perRow)));
        final radius = BorderRadius.all(Radius.circular(perRow == tabs.length ? AtlasRadii.pill : AtlasRadii.xl));
        const segmentRadius = BorderRadius.all(Radius.circular(AtlasRadii.pill));

        void pick(OutfitsTab t) {
          if (t != selected) unawaited(HapticFeedback.selectionClick());
          onSelected(t);
        }

        Widget segment(OutfitsTab t) => Expanded(
          child: Semantics(
            button: true,
            selected: t == selected,
            label: _tabLabels(context.l10n)[t],
            onTap: () => pick(t),
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: t == selected ? context.palette.violetCard : null,
                borderRadius: segmentRadius,
                boxShadow: t == selected ? context.shadows.lift : null,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: Key('outfits.tab.${t.name}'),
                  borderRadius: segmentRadius,
                  onTap: () => pick(t),
                  child: SizedBox(
                    height: height,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs),
                        child: Text(
                          _tabLabels(context.l10n)[t]!,
                          maxLines: 1,
                          softWrap: false,
                          style: style?.copyWith(color: t == selected ? context.palette.onAccent : context.palette.ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // A hairline between two segments of a row that are both unselected.
        Widget hairline(OutfitsTab left, OutfitsTab right) => Container(
          width: 1,
          height: height * 0.5,
          color: left == selected || right == selected ? context.palette.sheenClear : context.palette.hairline,
        );

        final rows = [
          for (var i = 0; i < tabs.length; i += perRow)
            Row(
              children: [
                for (var j = i; j < i + perRow; j++) ...[if (j > i) hairline(tabs[j - 1], tabs[j]), segment(tabs[j])],
              ],
            ),
        ];
        return DecoratedBox(
          key: Key('outfits.tabs.rows${rows.length}'),
          decoration: BoxDecoration(
            color: context.palette.surface.withValues(alpha: 0.86),
            borderRadius: radius,
            border: Border.all(color: context.palette.surface, width: 1.5),
            boxShadow: context.shadows.tile,
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, r) in rows.indexed) ...[if (i > 0) const SizedBox(height: 3), r],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Suggestions extends ConsumerWidget {
  const _Suggestions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(generateControllerProvider);
    final c = ref.read(generateControllerProvider.notifier);
    // The stylist's choice arriving on the outfits shown is said once, while
    // this tab is in view (the card's label is read with its title).
    ref.listen(generateControllerProvider.select((s) => s.result), (before, after) {
      final chosen = after?.chosenTempId;
      if (after == null || chosen == null || before?.pickId != after.pickId || before?.chosenTempId != null) return;
      if (!TickerMode.valuesOf(context).enabled) return;
      final index = after.outfits.indexWhere((o) => o.tempId == chosen) + 1;
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          context.l10n.outfitsChosenAnnounce(index),
          TextDirection.ltr,
        ),
      );
    });
    final text = Theme.of(context).textTheme;
    final generating = s.phase == GeneratePhase.generating;
    final result = s.result;
    final used = result?.weatherUsed;
    const occasions = [null, ...outfitOccasions];

    Widget padded(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
      child: child,
    );

    return SliverList.list(
      children: [
        padded(const WeatherStrip()),
        const SizedBox(height: AtlasSpacing.lg),
        padded(
          Semantics(
            header: true,
            child: Text(
              context.l10n.outfitsWhere,
              style: text.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: context.palette.ink,
                fontSize: 24,
              ),
            ),
          ),
        ),
        const SizedBox(height: AtlasSpacing.xs),
        LooklyPillRow(
          pills: [
            for (final o in occasions)
              LooklyPill(
                key: Key('outfits.occasion.${o ?? 'any'}'),
                label: o == null ? context.l10n.outfitsAnyOccasion : OutfitLabels.occasion(o),
                selected: s.occasion == o,
              ),
          ],
          onSelected: generating ? null : (i) => c.chooseOccasion(occasions[i]),
        ),
        const SizedBox(height: AtlasSpacing.md),
        padded(
          LooklyPillButton(
            tapKey: const Key('outfits.generate'),
            label: result == null ? context.l10n.calendarChoose : context.l10n.chatReplyOther,
            glyph: result == null ? LucideGlyph.sparkles : LucideGlyph.refresh,
            loading: generating,
            expand: true,
            onPressed: c.generate,
          ),
        ),
        if (s.phase == GeneratePhase.failed) ...[
          const SizedBox(height: AtlasSpacing.sm),
          padded(
            Text(
              s.failure is NoNetworkFailure
                  ? context.l10n.outfitsOffline
                  : s.failure?.userMessage ?? context.l10n.outfitsFailed,
              key: const Key('outfits.failure'),
              style: text.bodyMedium?.copyWith(color: context.palette.error),
            ),
          ),
        ],
        if (generating && result == null)
          padded(SizedBox(height: 420, child: LoadingView(items: 2, semanticLabel: context.l10n.outfitsChoosing))),
        if (result != null) ...[
          // The weather the outfits were made for is the weather card above
          // (owner, 2026-12-02: no extra line); only its absence is said.
          if (used == null) ...[
            const SizedBox(height: AtlasSpacing.sm),
            padded(Text(context.l10n.outfitsNoWeather, key: const Key('outfits.noWeather'), style: text.bodySmall)),
          ],
          const SizedBox(height: AtlasSpacing.md),
          if (result.outfits.isEmpty)
            padded(
              LooklyCard(
                key: const Key('outfits.empty'),
                opaque: true,
                padding: const EdgeInsets.all(AtlasSpacing.lg),
                child: Column(
                  children: [
                    Text(
                      result.message ?? context.l10n.outfitsNoneFound,
                      textAlign: TextAlign.center,
                      style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
                    ),
                    const SizedBox(height: AtlasSpacing.md),
                    LooklyPillButton(
                      tapKey: const Key('outfits.addItem'),
                      label: context.l10n.wardrobeAddItem,
                      glyph: LucideGlyph.camera,
                      expand: true,
                      onPressed: () => context.push(AtlasRoutes.wardrobeAdd),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final (i, o) in result.outfits.indexed) ...[
              padded(
                CandidateCard(
                  key: ValueKey(o.tempId),
                  candidate: o,
                  index: i + 1,
                  chosen: o.tempId == result.chosenTempId,
                  cold: used != null && used.temperature < 12,
                  choicePickId: result.showsChoiceText(o.tempId) ? result.pickId : null,
                ),
              ),
              const SizedBox(height: AtlasCards.gap),
            ],
        ],
      ],
    );
  }
}

class _OutfitList extends ConsumerWidget {
  const _OutfitList({required this.savedOnly});
  final bool savedOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = outfitListProvider(savedOnly);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    Widget boxed(Widget child) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
      sliver: SliverToBoxAdapter(child: child),
    );
    if (s.status == OutfitListStatus.loading) {
      return boxed(const SizedBox(height: 420, child: LoadingView()));
    }
    if (s.status == OutfitListStatus.failed) {
      // The page scrolls the state as a whole (never a scroller of its own
      // under the tab bar), centred in at least this height.
      return boxed(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 420),
          child: s.failure is NoNetworkFailure
              ? OfflineStateView(onRetry: c.refresh)
              : ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.refresh),
        ),
      );
    }
    if (s.outfits.isEmpty) return boxed(_Empty(savedOnly: savedOnly));
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
      sliver: SliverMainAxisGroup(
        slivers: [
          if (s.failure case final failure?)
            SliverToBoxAdapter(
              child: RefreshFailedBanner(message: failure.userMessage, onRetry: c.refresh),
            ),
          SliverList.separated(
            itemCount: s.outfits.length,
            separatorBuilder: (_, _) => const SizedBox(height: AtlasCards.gap),
            itemBuilder: (context, i) =>
                _OutfitRow(outfit: s.outfits[i], onExpired: c.refreshImages, markSaved: !savedOnly),
          ),
        ],
      ),
    );
  }
}

/// Nothing saved yet: the owner's bookmark-and-rack illustration (the
/// mockup's); nothing made yet: the approved outfit illustration. Then a hint.
class _Empty extends StatelessWidget {
  const _Empty({required this.savedOnly});
  final bool savedOnly;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: Key(savedOnly ? 'outfits.saved.empty' : 'outfits.recent.empty'),
      opaque: true,
      padding: const EdgeInsets.all(AtlasSpacing.lg),
      child: Column(
        children: [
          if (savedOnly)
            const IllustrationTile(
              child: Image(
                image: AssetImage('assets/illustrations/empty_saved.webp'),
                height: 220,
                excludeFromSemantics: true,
              ),
            )
          else
            // With its "+18°" (the picture's weather pill is empty without it).
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: const Illustration(asset: 'assets/illustrations/intro_outfit.webp'),
            ),
          const SizedBox(height: AtlasSpacing.md),
          Text(
            savedOnly ? context.l10n.outfitsNoSaved : context.l10n.outfitsNone,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 26),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            context.l10n.outfitsEmptyBody,
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// A saved (or recent) outfit: its clothes in a 2×2 collage, then the title,
/// the day it was made and the weather it was made for.
class _OutfitRow extends StatelessWidget {
  const _OutfitRow({required this.outfit, required this.onExpired, required this.markSaved});
  final OutfitSummary outfit;
  final VoidCallback onExpired;

  /// In "So‘nggi": a bookmark on the outfits that are saved (every one in
  /// "Saqlangan" is).
  final bool markSaved;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = outfitTitle(outfit);
    final weather = OutfitLabels.snapshotTag(
      temperature: outfit.weatherSnapshot.temperature,
      condition: outfit.weatherSnapshot.condition,
    );
    final date = dayMonth(outfit.createdAt.toLocal());
    final items = outfit.items.take(4).toList();
    return LooklyCard(
      key: Key('outfit.list.${outfit.id}'),
      padding: const EdgeInsets.all(AtlasSpacing.sm),
      onTap: () => context.push(AtlasRoutes.outfitDetail(outfit.id)),
      child: LayoutBuilder(
        builder: (context, box) {
          // Two tiles across, a little over a third of the card; a bit
          // wider than tall, as in the mockup.
          final tile = ((box.maxWidth * 0.42 - AtlasSpacing.xs) / 2).clamp(44.0, 68.0);
          final collageWidth = tile * 2 + AtlasSpacing.xs;
          // With large text on a narrow phone the words get the full width:
          // the four tiles in a row, the text below.
          final room = box.maxWidth - collageWidth - 2 * AtlasSpacing.xs - 1;
          final stacked = room < 150 || room < _needs(context, title, weather?.$2);
          final rowTile = stacked ? (box.maxWidth - 3 * AtlasSpacing.xs) / 4 : tile;
          final collage = Semantics(
            label: items.map((i) => OutfitLabels.role(i.role)).join(', '),
            excludeSemantics: true,
            child: SizedBox(
              width: stacked ? box.maxWidth : collageWidth,
              child: Wrap(
                spacing: AtlasSpacing.xs,
                runSpacing: AtlasSpacing.xs,
                children: [
                  for (final item in items)
                    ClipRRect(
                      borderRadius: AtlasRadii.field,
                      child: ColoredBox(
                        color: context.palette.cutout,
                        child: SizedBox(
                          width: rowTile,
                          height: rowTile * 0.92,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: StoredItemImage(image: item.image, onExpired: onExpired, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
          final details = Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: context.palette.ink,
                        fontSize: 18,
                        height: 1.2,
                      ),
                    ),
                  ),
                  if (markSaved && outfit.isSaved)
                    Padding(
                      padding: const EdgeInsets.only(left: AtlasSpacing.xxs),
                      child: Semantics(
                        label: context.l10n.outfitsSavedBadge,
                        child: LucideIcon(LucideGlyph.bookmarkFilled, color: context.palette.accent),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AtlasSpacing.xxs),
              Text(date, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
              if (weather != null) ...[
                const SizedBox(height: AtlasSpacing.sm),
                _WeatherTag(glyph: weather.$1, label: weather.$2, spoken: weather.$3),
              ],
            ],
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                collage,
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AtlasSpacing.xxs,
                    AtlasSpacing.sm,
                    AtlasSpacing.xxs,
                    AtlasSpacing.xxs,
                  ),
                  child: details,
                ),
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                collage,
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs, vertical: AtlasSpacing.xs),
                  color: context.palette.hairline,
                ),
                Expanded(child: details),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The width the words beside the collage need at the current text size:
  /// the weather tag on one line and the title's longest word.
  static double _needs(BuildContext context, String title, String? tag) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    double width(String s, TextStyle? style) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final titleStyle = text.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 18);
    final word = title.split(' ').map((w) => width(w, titleStyle)).fold(0.0, math.max);
    // The tag: its padding, the icon and the gap around the words.
    final tagWidth = tag == null
        ? 0.0
        : width(tag, text.labelLarge?.copyWith(fontWeight: FontWeight.w700)) + 2 * AtlasSpacing.sm + 18 + 6;
    return math.max(word + 24, tagWidth);
  }
}

class _WeatherTag extends StatelessWidget {
  const _WeatherTag({required this.glyph, required this.label, required this.spoken});
  final LucideGlyph glyph;
  final String label;

  /// [label] as a screen reader says it ("12 daraja, Momaqaldiroq").
  final String spoken;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 6),
      decoration: BoxDecoration(
        color: context.palette.accentSoft,
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LucideIcon(glyph, size: 18, color: context.palette.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              semanticsLabel: spoken,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: context.palette.accentStrong, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
