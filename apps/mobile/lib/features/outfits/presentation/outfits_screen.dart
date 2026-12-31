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
import '../../../core/weather/presentation/weather_button.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/empty_picture_card.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_header.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_pill_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/outfit_composition.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/outfit.dart';
import '../domain/outfit_candidate.dart';
import '../domain/outfit_title.dart';
import '../providers.dart';
import 'calendar_view.dart';
import 'candidate_card.dart';
import 'generate_controller.dart';
import 'outfit_images.dart';
import 'outfit_list_controller.dart';

/// The choice of occasions: an ordinary day, chosen from the start, first.
final _occasions = [GenerateState.everyday, ...outfitOccasions.where((o) => o != GenerateState.everyday)];

/// Obrazlar (owner's canvas, 2026-12-30): outfits for today, the saved ones,
/// the recent ones and the calendar (G3), switched by a row of tabs.
class OutfitsScreen extends ConsumerWidget {
  const OutfitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(outfitsTabProvider);
    return AtlasPage(
      title: context.l10n.outfitsTitle,
      header: LooklyHeader(title: context.l10n.outfitsTitle, actions: const [WeatherButton()]),
      onRefresh: switch (tab) {
        OutfitsTab.suggest => null,
        OutfitsTab.saved => () => ref.read(outfitListProvider(true).notifier).refresh(),
        OutfitsTab.recent => () => ref.read(outfitListProvider(false).notifier).refresh(),
        OutfitsTab.calendar => () => ref.read(calendarControllerProvider.notifier).refresh(),
      },
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 10, AtlasSpacing.screen, 0),
          sliver: SliverToBoxAdapter(
            child: _TabSwitch(
              key: const Key('outfits.tabs'),
              selected: tab,
              onSelected: ref.read(outfitsTabProvider.notifier).show,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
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

/// The four sections in a row, the open one violet and underlined; the
/// labels shrink together rather than be cut, and with large text on a
/// narrow phone the row scrolls sideways. Each is a 48 pt tab a screen
/// reader reads as selected or not.
class _TabSwitch extends StatelessWidget {
  const _TabSwitch({super.key, required this.selected, required this.onSelected});
  final OutfitsTab selected;
  final ValueChanged<OutfitsTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scaler = MediaQuery.textScalerOf(context);
    final style = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontSize: 14, height: 1.3, fontWeight: FontWeight.w700);
    void pick(OutfitsTab t) {
      if (t != selected) unawaited(HapticFeedback.selectionClick());
      onSelected(t);
    }

    double widthOf(String label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width + 4;
    }

    final labels = _tabLabels(context.l10n);
    return LayoutBuilder(
      builder: (context, box) {
        final widths = {for (final t in OutfitsTab.values) t: widthOf(labels[t]!)};
        final needed = widths.values.reduce((a, b) => a + b);
        // The room left over is shared equally, as the drawing shares it.
        final spare = math.max(0.0, box.maxWidth - needed) / OutfitsTab.values.length;
        final gap = needed > box.maxWidth ? AtlasSpacing.md : 0.0;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: gap == 0 ? const NeverScrollableScrollPhysics() : null,
          child: Row(
            children: [
              for (final t in OutfitsTab.values)
                Semantics(
                  button: true,
                  selected: t == selected,
                  label: labels[t],
                  onTap: () => pick(t),
                  excludeSemantics: true,
                  child: InkWell(
                    key: Key('outfits.tab.${t.name}'),
                    onTap: () => pick(t),
                    child: Container(
                      width: widths[t]! + spare + gap,
                      height: math.max(48, 26 + scaler.scale(18)),
                      // The thicker line under the open tab leaves its label in line
                      // with the others.
                      padding: EdgeInsets.only(bottom: t == selected ? 0 : 2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: t == selected ? p.accent : p.hairline,
                            width: t == selected ? 3 : 1,
                          ),
                        ),
                      ),
                      child: Text(
                        labels[t]!,
                        maxLines: 1,
                        softWrap: false,
                        style: style?.copyWith(color: t == selected ? p.accent : p.textSecondary),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Suggestions extends ConsumerStatefulWidget {
  const _Suggestions();

  @override
  ConsumerState<_Suggestions> createState() => _SuggestionsState();
}

class _SuggestionsState extends ConsumerState<_Suggestions> {
  /// The outfit the user moved on to; null: the featured one.
  String? _current;

  /// Those already shown: "Boshqasi" goes on to one not seen yet, and asks
  /// for new ones after the last.
  final _seen = <String>{};

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = ref.watch(generateControllerProvider);
    final c = ref.read(generateControllerProvider.notifier);
    ref.listen(generateControllerProvider.select((s) => s.result), (before, after) {
      final same = after != null && before != null && after.pickId == before.pickId && _sameOutfits(before, after);
      if (!same) {
        setState(() {
          _current = null;
          _seen.clear();
        });
      }
      // The stylist's choice arriving on the outfits shown is said once,
      // while this tab is in view.
      final chosen = after?.chosenTempId;
      if (!same || chosen == null || before.chosenTempId != null) return;
      if (!TickerMode.valuesOf(context).enabled) return;
      final index = after.outfits.indexWhere((o) => o.tempId == chosen) + 1;
      unawaited(SemanticsService.sendAnnouncement(View.of(context), l.outfitsChosenAnnounce(index), TextDirection.ltr));
    });
    final text = Theme.of(context).textTheme;
    final generating = s.phase == GeneratePhase.generating;
    final result = s.result;
    final shown = result?.outfits.where((o) => o.tempId == _current).firstOrNull ?? result?.featured;

    void another() {
      final outfits = result!.outfits;
      _seen.add(shown!.tempId);
      final at = outfits.indexOf(shown);
      final next = [...outfits.skip(at + 1), ...outfits.take(at)].where((o) => !_seen.contains(o.tempId)).firstOrNull;
      // After a failure the ones shown are not the ones asked for last.
      if (next == null || s.phase == GeneratePhase.failed) {
        c.generate();
      } else {
        setState(() => _current = next.tempId);
      }
    }

    Widget padded(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
      child: child,
    );

    final Widget body;
    if (generating && shown == null) {
      body = SizedBox(height: 420, child: LoadingView(items: 2, semanticLabel: l.outfitsChoosing));
    } else if (shown != null) {
      body = CandidateCard(
        key: ValueKey(shown.tempId),
        candidate: shown,
        index: result!.outfits.indexOf(shown) + 1,
        occasion: result.occasion,
        weatherKnown: result.weatherUsed != null,
        chosen: shown.tempId == result.chosenTempId,
        changing: generating,
        onAnother: another,
      );
    } else {
      final none = result != null;
      body = LooklyCard(
        key: Key(none ? 'outfits.empty' : 'outfits.start'),
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const OutfitComposition(pieces: [], semanticLabel: '', height: 292),
            const SizedBox(height: AtlasSpacing.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      none && s.itemId != null ? l.outfitsNoneWithItem : l.outfitsWhere,
                      style: text.titleLarge?.copyWith(fontSize: 17),
                    ),
                  ),
                  const SizedBox(height: AtlasSpacing.xxs),
                  Text(
                    none ? result.message ?? l.outfitsNoneFound : l.homeOutfitLine,
                    style: text.bodyMedium?.copyWith(fontSize: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            if (none) ...[
              LooklyPillButton(
                tapKey: const Key('outfits.addItem'),
                label: l.wardrobeAddItem,
                glyph: LucideGlyph.camera,
                expand: true,
                onPressed: () => context.push(AtlasRoutes.wardrobeAdd),
              ),
              const SizedBox(height: AtlasSpacing.xs),
              // After clothes were added, or in other weather.
              LooklyPillButton(
                tapKey: const Key('outfits.askAgain'),
                label: l.commonRetry,
                glyph: LucideGlyph.refresh,
                filled: false,
                expand: true,
                onPressed: c.generate,
              ),
            ] else
              LooklyPillButton(
                tapKey: const Key('outfits.generate'),
                label: l.calendarChoose,
                glyph: LucideGlyph.sparkles,
                expand: true,
                onPressed: c.generate,
              ),
          ],
        ),
      );
    }

    return SliverList.list(
      children: [
        LooklyPillRow(
          pills: [
            for (final o in _occasions)
              LooklyPill(key: Key('outfits.occasion.$o'), label: OutfitLabels.occasion(o), selected: s.occasion == o),
          ],
          // A tap makes outfits for it.
          onSelected: generating
              ? null
              : (i) {
                  final o = _occasions[i];
                  final here = result != null && result.outfits.isNotEmpty && s.phase != GeneratePhase.failed;
                  if (o == s.occasion && here) return;
                  c.chooseOccasion(o);
                  c.generate();
                },
        ),
        const SizedBox(height: 12),
        if (s.phase == GeneratePhase.failed) ...[
          padded(
            Semantics(
              liveRegion: true,
              child: Text(
                s.failure is NoNetworkFailure ? l.outfitsOffline : s.failure?.userMessage ?? l.outfitsFailed,
                key: const Key('outfits.failure'),
                style: text.bodyMedium?.copyWith(color: context.palette.error),
              ),
            ),
          ),
          // The outfits shown are still the earlier ones.
          if (shown != null) ...[
            const SizedBox(height: AtlasSpacing.xs),
            padded(
              LooklyPillButton(
                tapKey: const Key('outfits.retry'),
                label: l.commonRetry,
                glyph: LucideGlyph.refresh,
                filled: false,
                expand: true,
                onPressed: c.generate,
              ),
            ),
          ],
          const SizedBox(height: AtlasSpacing.sm),
        ],
        padded(body),
      ],
    );
  }

  static bool _sameOutfits(GeneratedOutfits a, GeneratedOutfits b) =>
      a.outfits.length == b.outfits.length &&
      [for (final (i, o) in a.outfits.indexed) o.tempId == b.outfits[i].tempId].every((same) => same);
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

/// Nothing saved yet: the owner's bookmark-and-rack illustration; nothing made
/// yet: the approved outfit illustration. Then a hint.
class _Empty extends StatelessWidget {
  const _Empty({required this.savedOnly});
  final bool savedOnly;

  @override
  Widget build(BuildContext context) => EmptyPictureCard(
    key: Key(savedOnly ? 'outfits.saved.empty' : 'outfits.recent.empty'),
    illustration: 'assets/illustrations/${savedOnly ? 'empty_saved' : 'intro_outfit'}.webp',
    title: savedOnly ? context.l10n.outfitsNoSaved : context.l10n.outfitsNone,
    message: context.l10n.outfitsEmptyBody,
  );
}

/// A saved (or recent) outfit: its clothes as one picture, then the title,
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
    return LooklyCard(
      key: Key('outfit.list.${outfit.id}'),
      padding: const EdgeInsets.all(AtlasSpacing.sm),
      onTap: () => context.push(AtlasRoutes.outfitDetail(outfit.id)),
      child: LayoutBuilder(
        builder: (context, box) {
          final pictureWidth = (box.maxWidth * 0.42).clamp(96.0, 144.0);
          // With large text on a narrow phone the words get the full width,
          // under the picture.
          final room = box.maxWidth - pictureWidth - 2 * AtlasSpacing.xs - 1;
          final stacked = room < 150 || room < _needs(context, title, weather?.$2);
          final width = stacked ? math.min(box.maxWidth, 220.0) : pictureWidth;
          final collage = SizedBox(
            width: width,
            child: OutfitComposition(
              // The shape of the picture on Home.
              height: width * 276 / 294,
              radius: 14,
              semanticLabel: outfit.items.map((i) => OutfitLabels.role(i.role)).join(', '),
              pieces: [
                for (final item in outfit.items)
                  OutfitPiece(
                    place: OutfitPlace.of(item.role),
                    picture: StoredItemImage(image: item.image, onExpired: onExpired, fit: BoxFit.contain),
                  ),
              ],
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
                Center(child: collage),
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

  /// The width the words beside the picture need at the current text size:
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
