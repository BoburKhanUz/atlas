import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/outfit_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/outfit_candidate.dart';
import '../providers.dart';
import 'candidate_actions.dart';
import 'generate_controller.dart';

/// The made outfit on Outfits (owner's canvas, 2026-12-30): the clothes as
/// one picture, what it is for, "Boshqasi" (the next one) and "Ko‘rish" (its
/// page: why it fits, saving, a like, a report). The one the stylist chose
/// says so in its title.
class CandidateCard extends ConsumerWidget {
  const CandidateCard({
    super.key,
    required this.candidate,
    required this.index,
    required this.occasion,
    required this.weatherKnown,
    required this.chosen,
    required this.changing,
    required this.onAnother,
  });

  final OutfitCandidate candidate;

  /// Position among the made ones (1-based).
  final int index;
  final String? occasion;

  /// It was made for a known weather.
  final bool weatherKnown;

  /// The stylist chose this one.
  final bool chosen;

  /// New ones are being made.
  final bool changing;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final id = candidate.tempId;
    final c = ref.watch(generateControllerProvider.select((s) => s.candidate(id)));
    final text = Theme.of(context).textTheme;
    final which = chosen ? l.candidateChosen : l.candidateVariant(index);
    final title = occasion == null ? which : '${OutfitLabels.occasion(occasion!)}, ${which.toLowerCase()}';
    final count = candidate.items.length;
    return LooklyCard(
      key: Key('candidate.$id'),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CandidateComposition(
            candidate: candidate,
            height: 292,
            around: ref.watch(generateControllerProvider.select((s) => s.itemId)),
          ),
          const SizedBox(height: AtlasSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, key: Key('candidate.$id.title'), style: text.titleLarge?.copyWith(fontSize: 17)),
                ),
                const SizedBox(height: AtlasSpacing.xxs),
                Text(
                  weatherKnown ? l.outfitItemsForToday(count) : '${l.outfitItemCount(count)}. ${l.outfitsNoWeather}',
                  style: text.bodyMedium?.copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
          CandidateStatus(tempId: id, state: c),
          const SizedBox(height: AtlasSpacing.sm),
          LayoutBuilder(
            builder: (context, box) {
              final another = LooklyPillButton(
                tapKey: const Key('outfits.another'),
                label: l.outfitsAnother,
                glyph: LucideGlyph.refresh,
                filled: false,
                expand: true,
                loading: changing,
                onPressed: changing ? null : onAnother,
              );
              final view = LooklyPillButton(
                tapKey: Key('candidate.$id.open'),
                label: l.commonView,
                expand: true,
                loading: c.busy,
                onPressed: c.busy || c.save == SaveStatus.unknown ? null : () => openCandidate(context, ref, id),
              );
              return box.maxWidth >= MediaQuery.textScalerOf(context).scale(270)
                  ? Row(
                      children: [
                        Expanded(child: another),
                        const SizedBox(width: AtlasSpacing.xs),
                        Expanded(child: view),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        view,
                        const SizedBox(height: AtlasSpacing.xs),
                        another,
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }
}

/// Why the outfit's page did not open: storing it is being checked, is not
/// known, or failed.
class CandidateStatus extends ConsumerWidget {
  const CandidateStatus({super.key, required this.tempId, required this.state});
  final String tempId;
  final CandidateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final ctl = ref.read(generateControllerProvider.notifier);
    if (state.save == SaveStatus.unknown) {
      return Padding(
        padding: const EdgeInsets.only(top: AtlasSpacing.sm),
        child: LooklyNotice(
          key: Key('candidate.$tempId.unknown'),
          glyph: LucideGlyph.circleHelp,
          liveRegion: true,
          compact: true,
          message: l.candidateSaveUnknown,
          actions: [
            LooklyNoticeAction(
              key: Key('candidate.$tempId.recheck'),
              label: l.candidateCheckAgain,
              glyph: LucideGlyph.refresh,
              onPressed: () => ctl.recheck(tempId),
            ),
            LooklyNoticeAction(
              key: Key('candidate.$tempId.openSaved'),
              label: l.candidateSavedList,
              glyph: LucideGlyph.bookmark,
              onPressed: () {
                ref.read(outfitsTabProvider.notifier).show(OutfitsTab.saved);
                context.go(AtlasRoutes.outfits); // from Home too
              },
            ),
            LooklyNoticeAction(
              key: Key('candidate.$tempId.saveAgain'),
              label: l.candidateSaveOnceMore,
              glyph: LucideGlyph.bookmarkPlus,
              onPressed: () => _confirmSaveAgain(context, ctl),
            ),
          ],
        ),
      );
    }
    final message = switch (state.save) {
      SaveStatus.checking => l.candidateChecking,
      SaveStatus.failed => state.failure?.userMessage ?? l.candidateSaveFailed,
      _ => null,
    };
    if (message == null) return const SizedBox.shrink();
    final failed = state.save == SaveStatus.failed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.xxs, AtlasSpacing.xs, AtlasSpacing.xxs, 0),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          key: Key('candidate.$tempId.status'),
          style: text.bodyMedium?.copyWith(
            fontSize: 14,
            color: failed ? context.palette.error : context.palette.textSecondary,
          ),
        ),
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
