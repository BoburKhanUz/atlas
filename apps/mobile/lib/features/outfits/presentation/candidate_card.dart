import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai_report/domain/ai_report.dart';
import '../../../core/ai_report/presentation/ai_report_action.dart';
import '../../../core/catalog/outfit_labels.dart';
import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/outfit.dart';
import '../domain/outfit_candidate.dart';
import '../providers.dart';
import 'generate_controller.dart';
import 'outfit_images.dart';

/// One generated candidate (the Outfits mockup): the score, the clothes on
/// cut-out tiles, the reasons, the explanation with "Nega aynan shu?", then
/// like / dislike / save, with the honest save status (D4). The outfit the
/// stylist chose carries a "Stilist tanlovi" label; when it shows the
/// stylist's own text, "Shikoyat qilish" ends the row of "Nega aynan shu?"
/// (the engine's texts get none: no AI wrote them).
class CandidateCard extends ConsumerStatefulWidget {
  const CandidateCard({
    super.key,
    required this.candidate,
    this.index,
    this.chosen = false,
    this.cold = false,
    this.choicePickId,
  });
  final OutfitCandidate candidate;

  /// The stylist's choice whose text this card shows (its pick id): the
  /// card offers to report it. Null for a card showing the engine's text.
  final String? choicePickId;

  /// Position among the candidates (1-based), read out as "1-variant".
  final int? index;

  /// The stylist chose this outfit among the candidates.
  final bool chosen;

  /// The weather it was made for is cold (a snowflake on "Ob-havoga mos").
  final bool cold;

  @override
  ConsumerState<CandidateCard> createState() => _CandidateCardState();
}

class _CandidateCardState extends ConsumerState<CandidateCard> {
  bool _why = false;

  @override
  Widget build(BuildContext context) {
    final o = widget.candidate;
    final id = o.tempId;
    final c = ref.watch(generateControllerProvider.select((s) => s.candidate(id)));
    final ctl = ref.read(generateControllerProvider.notifier);
    final text = Theme.of(context).textTheme;
    final explanation = o.explanation;
    final reasons = readableReasons(o);
    final codes = o.reasons;

    final canFeedback = !(c.busy || c.save == SaveStatus.unknown);
    final like = _feedback(
      key: Key('candidate.$id.like'),
      label: context.l10n.candidateLike,
      glyph: LucideGlyph.thumbsUp,
      selectedGlyph: LucideGlyph.thumbsUpFilled,
      selected: c.feedback == OutfitFeedback.liked,
      onPressed: canFeedback ? () => ctl.feedback(id, OutfitFeedback.liked) : null,
    );
    final dislike = _feedback(
      key: Key('candidate.$id.dislike'),
      label: context.l10n.candidateDislike,
      glyph: LucideGlyph.thumbsDown,
      selectedGlyph: LucideGlyph.thumbsDownFilled,
      selected: c.feedback == OutfitFeedback.disliked,
      onPressed: canFeedback ? () => ctl.feedback(id, OutfitFeedback.disliked) : null,
    );
    final Widget? save = c.isSaved && c.outfitId != null
        ? LooklyPillButton(
            tapKey: Key('candidate.$id.open'),
            label: context.l10n.candidateOpen,
            semanticLabel: context.l10n.candidateOpenSaved,
            glyph: LucideGlyph.bookmarkFilled,
            filled: false,
            dense: true,
            expand: true,
            onPressed: () => context.push(AtlasRoutes.outfitDetail(c.outfitId!)),
          )
        : c.save == SaveStatus.unknown
        ? null
        : LooklyPillButton(
            tapKey: Key('candidate.$id.save'),
            label: c.save == SaveStatus.failed ? context.l10n.candidateSaveAgain : context.l10n.commonSave,
            glyph: LucideGlyph.bookmark,
            loading: c.save == SaveStatus.saving || c.save == SaveStatus.checking,
            dense: true,
            expand: true,
            onPressed: c.busy ? null : () => ctl.save(id),
          );
    final labels = [
      context.l10n.candidateLike,
      context.l10n.candidateDislike,
      c.save == SaveStatus.failed ? context.l10n.candidateSaveAgain : context.l10n.commonSave,
    ];

    return LooklyCard(
      key: Key('candidate.$id'),
      padding: const EdgeInsets.all(AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  // Fades in when the choice arrives on a card in view (a card
                  // built later shows it at once).
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : AtlasMotion.normal,
                    switchInCurve: AtlasMotion.curve,
                    child: widget.chosen ? _ChosenLabel(key: Key('candidate.$id.chosen')) : const SizedBox.shrink(),
                  ),
                ),
              ),
              const SizedBox(width: AtlasSpacing.xs),
              _ScoreBadge(score: o.score.round(), index: widget.index, chosen: widget.chosen),
            ],
          ),
          const SizedBox(height: AtlasSpacing.sm),
          _Tiles(candidate: o),
          if (reasons.isNotEmpty) ...[
            const SizedBox(height: AtlasSpacing.sm),
            Wrap(
              spacing: AtlasSpacing.xs,
              runSpacing: AtlasSpacing.xs,
              children: [
                for (final (i, r) in reasons.take(_why ? reasons.length : 3).indexed)
                  _Reason(
                    label: r,
                    glyph: _reasonGlyph(i < codes.length ? codes[i] : null, cold: widget.cold),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AtlasSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
            child: Text(
              explanation ?? context.l10n.candidateExplanation,
              key: Key('candidate.$id.explanation'),
              maxLines: _why ? null : 3,
              overflow: _why ? null : TextOverflow.ellipsis,
              style: text.bodyLarge?.copyWith(color: context.palette.textSecondary, fontSize: 15, height: 1.4),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _WhyLink(key: Key('candidate.$id.why'), open: _why, onTap: () => setState(() => _why = !_why)),
              if (widget.choicePickId case final pickId?) _ChoiceReport(tempId: id, pickId: pickId),
            ],
          ),
          _Status(tempId: id, state: c),
          LayoutBuilder(
            builder: (context, box) {
              // Three pills in a row when their labels fit (the mockup);
              // otherwise saving gets its own row.
              const gap = 6.0;
              final need = labels.map((l) => LooklyPillButton.denseWidth(context, l)).reduce(math.max);
              if (save != null && need * 3 + gap * 2 <= box.maxWidth) {
                return Row(
                  children: [
                    Expanded(child: like),
                    const SizedBox(width: gap),
                    Expanded(child: dislike),
                    const SizedBox(width: gap),
                    Expanded(child: save),
                  ],
                );
              }
              // Two feedback pills side by side when they fit, otherwise
              // each pill on its own row (large text on a narrow phone).
              final twoFit = need * 2 + gap <= box.maxWidth;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (twoFit)
                    Row(
                      children: [
                        Expanded(child: like),
                        const SizedBox(width: gap),
                        Expanded(child: dislike),
                      ],
                    )
                  else ...[
                    like,
                    const SizedBox(height: gap),
                    dislike,
                  ],
                  if (save != null) ...[const SizedBox(height: gap), save],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _feedback({
    required Key key,
    required String label,
    required LucideGlyph glyph,
    required LucideGlyph selectedGlyph,
    required bool selected,
    required VoidCallback? onPressed,
  }) => LooklyPillButton(
    tapKey: key,
    label: label,
    glyph: selected ? selectedGlyph : glyph,
    filled: false,
    selected: selected,
    dense: true,
    expand: true,
    onPressed: onPressed,
  );
}

/// The icon of a reason by its code (the label is the server's text).
LucideGlyph _reasonGlyph(String? code, {required bool cold}) => switch (code) {
  'weather' => cold ? LucideGlyph.snowflake : LucideGlyph.sun,
  'warm_layers' => LucideGlyph.layers,
  'rain_ready' => LucideGlyph.umbrella,
  'snow_ready' => LucideGlyph.snowflake,
  'wind_ready' => LucideGlyph.wind,
  'occasion' => LucideGlyph.calendar,
  'color_harmony' || 'neutral_balance' || 'color_profile' => LucideGlyph.sparkles,
  'style_match' => LucideGlyph.shirt,
  'preference' => LucideGlyph.heart,
  _ => LucideGlyph.check,
};

/// The clothes on cut-out tiles: up to four across; more scroll sideways.
/// Each tile is read as "Palto, tashqi kiyim".
class _Tiles extends StatelessWidget {
  const _Tiles({required this.candidate});
  final OutfitCandidate candidate;

  @override
  Widget build(BuildContext context) {
    final items = candidate.items;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = AtlasSpacing.xs;
        final across = items.length.clamp(1, 4);
        final width = (box.maxWidth - gap * (across - 1)) / across;
        final height = math.min(width * 1.1, 104.0);
        return SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: items.length > 4 ? null : const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: gap),
            itemBuilder: (context, i) {
              final item = items[i];
              final name = WardrobeLabels.subcategory(item.subcategory ?? item.category);
              final role = OutfitLabels.role(item.layeringRole);
              return Semantics(
                label: role.isEmpty ? name : '$name, ${role.toLowerCase()}',
                excludeSemantics: true,
                child: ClipRRect(
                  borderRadius: AtlasRadii.field,
                  child: ColoredBox(
                    color: context.palette.cutout,
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: GeneratedItemImage(itemId: item.id, imageUrl: item.imageUrl, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.score, required this.index, required this.chosen});
  final int score;

  /// Read first ("1-variant, moslik 86 foiz"): the card has no visible title.
  final int? index;

  /// The stylist's choice: read with the title ("2-variant, stilist tanlovi,
  /// moslik 80 foiz"); the label itself is not read again.
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final title = [
      if (index case final i?) context.l10n.candidateVariant(i),
      if (chosen) context.l10n.candidateChosen.toLowerCase(),
    ];
    return Semantics(
      label: [
        ...title,
        if (title.isEmpty)
          _capitalised(context.l10n.candidateMatchSpoken(score))
        else
          context.l10n.candidateMatchSpoken(score),
      ].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 3),
        decoration: BoxDecoration(
          gradient: context.palette.violetCard,
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          boxShadow: context.shadows.lift,
        ),
        child: Text(
          context.l10n.candidateMatch(score),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: context.palette.onAccent, fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
    );
  }
}

String _capitalised(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// "Stilist tanlovi": the outfit the stylist chose. Screen readers hear it
/// with the card's title (the score badge) and once when it arrives (the
/// Outfits screen announces it).
class _ChosenLabel extends StatelessWidget {
  const _ChosenLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 3),
        decoration: BoxDecoration(
          color: context.palette.accentSoft,
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          border: Border.all(color: context.palette.accentVivid),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LucideIcon(LucideGlyph.sparkles, size: 16, color: context.palette.accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.l10n.candidateChosen,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: context.palette.accentStrong, fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Reason extends StatelessWidget {
  const _Reason({required this.label, required this.glyph});
  final String label;
  final LucideGlyph glyph;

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
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: context.palette.accentStrong, fontWeight: FontWeight.w500, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Shikoyat qilish" on the card showing the stylist's choice text, the
/// mark once reported (kept in memory: the choice is not read again); gone
/// when a report found the choice gone.
class _ChoiceReport extends ConsumerWidget {
  const _ChoiceReport({required this.tempId, required this.pickId});
  final String tempId;
  final String pickId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (reported, gone) = ref.watch(
      generateControllerProvider.select((s) => (s.reportedChoices.contains(pickId), s.goneChoices.contains(pickId))),
    );
    if (gone) return const SizedBox.shrink();
    final ctl = ref.read(generateControllerProvider.notifier);
    return AiReportAction(
      target: AiReportTarget.outfitChoice(pickId),
      reported: reported,
      keyPrefix: 'candidate.$tempId',
      onSent: () => ctl.choiceReported(pickId),
      onGone: () => ctl.choiceGone(pickId),
    );
  }
}

/// "Nega aynan shu? ›" — opens the whole explanation and every reason;
/// "Qisqaroq" closes it. A 48 pt tap target.
class _WhyLink extends StatelessWidget {
  const _WhyLink({super.key, required this.open, required this.onTap});
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = open ? context.l10n.candidateLess : context.l10n.candidateWhy;
    return Semantics(
      button: true,
      expanded: open,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AtlasRadii.field,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: context.palette.accent, fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xxs),
                LucideIcon(open ? LucideGlyph.chevronUp : LucideGlyph.chevronRight, color: context.palette.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Status extends ConsumerWidget {
  const _Status({required this.tempId, required this.state});
  final String tempId;
  final CandidateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final ctl = ref.read(generateControllerProvider.notifier);
    final c = state;
    if (c.save == SaveStatus.checking) {
      return Text(context.l10n.candidateChecking, key: Key('candidate.$tempId.status'), style: text.bodySmall);
    }
    if (c.save == SaveStatus.unknown) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AtlasSpacing.xs),
        child: LooklyNotice(
          key: Key('candidate.$tempId.unknown'),
          glyph: LucideGlyph.circleHelp,
          liveRegion: true,
          compact: true,
          message: context.l10n.candidateSaveUnknown,
          actions: [
            LooklyNoticeAction(
              key: Key('candidate.$tempId.recheck'),
              label: context.l10n.candidateCheckAgain,
              glyph: LucideGlyph.refresh,
              onPressed: () => ctl.recheck(tempId),
            ),
            LooklyNoticeAction(
              key: Key('candidate.$tempId.openSaved'),
              label: context.l10n.candidateSavedList,
              glyph: LucideGlyph.bookmark,
              onPressed: () => ref.read(outfitsTabProvider.notifier).show(OutfitsTab.saved),
            ),
            LooklyNoticeAction(
              key: Key('candidate.$tempId.saveAgain'),
              label: context.l10n.candidateSaveOnceMore,
              glyph: LucideGlyph.bookmarkPlus,
              onPressed: () => _confirmSaveAgain(context, ctl),
            ),
          ],
        ),
      );
    }
    final message = switch (c) {
      CandidateState(save: SaveStatus.failed) => c.failure?.userMessage ?? context.l10n.candidateSaveFailed,
      CandidateState(feedbackFailed: true) => context.l10n.candidateFeedbackFailed,
      CandidateState(feedback: OutfitFeedback.liked) => context.l10n.candidateFeedbackLiked,
      CandidateState(feedback: OutfitFeedback.disliked) => context.l10n.candidateFeedbackDisliked,
      CandidateState(isSaved: true) => context.l10n.candidateSaved,
      _ => null,
    };
    if (message == null) return const SizedBox.shrink();
    final error = c.save == SaveStatus.failed || c.feedbackFailed;
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasSpacing.xs),
      child: Text(
        message,
        key: Key('candidate.$tempId.status'),
        style: text.bodySmall?.copyWith(color: error ? context.palette.error : context.palette.textSecondary),
      ),
    );
  }

  Future<void> _confirmSaveAgain(BuildContext context, GenerateController ctl) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.scrim,
      builder: (_) => LooklyConfirmDialog(
        title: context.l10n.candidateSaveAgainTitle,
        message: context.l10n.candidateSaveAgainMessage,
        confirmLabel: context.l10n.candidateSaveOnceMore,
        confirmKey: const Key('candidate.confirmSaveAgain'),
      ),
    );
    if (ok == true) await ctl.saveAgain(tempId);
  }
}
