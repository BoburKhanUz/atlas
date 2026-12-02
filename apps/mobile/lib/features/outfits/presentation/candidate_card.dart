import 'dart:math' as math;

import 'package:atlas_api/atlas_api.dart' show OutfitGenerateResponseOutfitsInner;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../wardrobe/presentation/wardrobe_labels.dart';
import '../data/generated_outfits.dart';
import '../data/outfits_repository.dart';
import '../providers.dart';
import 'generate_controller.dart';
import 'outfit_labels.dart';

/// One generated suggestion (the Outfits mockup): the score, the clothes on
/// cut-out tiles, the reasons, the explanation with "Nega aynan shu?", then
/// like / dislike / save, with the honest save status (D4).
class CandidateCard extends ConsumerStatefulWidget {
  const CandidateCard({super.key, required this.candidate, this.index, this.cold = false});
  final OutfitGenerateResponseOutfitsInner candidate;

  /// Position in the suggestions (1-based), read out as "1-variant".
  final int? index;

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
    final explanation = o.explanation.text;
    final reasons = readableReasons(o);
    final codes = o.reasons.toList();

    final canFeedback = !(c.busy || c.save == SaveStatus.unknown);
    final like = _feedback(
      key: Key('candidate.$id.like'),
      label: 'Yoqdi',
      icon: Icons.thumb_up_outlined,
      selectedIcon: Icons.thumb_up_rounded,
      selected: c.feedback == OutfitFeedback.liked,
      onPressed: canFeedback ? () => ctl.feedback(id, OutfitFeedback.liked) : null,
    );
    final dislike = _feedback(
      key: Key('candidate.$id.dislike'),
      label: 'Yoqmadi',
      icon: Icons.thumb_down_outlined,
      selectedIcon: Icons.thumb_down_rounded,
      selected: c.feedback == OutfitFeedback.disliked,
      onPressed: canFeedback ? () => ctl.feedback(id, OutfitFeedback.disliked) : null,
    );
    final Widget? save = c.isSaved && c.outfitId != null
        ? LooklyPillButton(
            tapKey: Key('candidate.$id.open'),
            label: 'Ochish',
            semanticLabel: 'Saqlangan obrazni ochish',
            icon: Icons.bookmark_rounded,
            filled: false,
            selected: true,
            dense: true,
            expand: true,
            onPressed: () => context.push(AtlasRoutes.outfitDetail(c.outfitId!)),
          )
        : c.save == SaveStatus.unknown
        ? null
        : LooklyPillButton(
            tapKey: Key('candidate.$id.save'),
            label: c.save == SaveStatus.failed ? 'Qayta saqlash' : 'Saqlash',
            icon: Icons.bookmark_border_rounded,
            loading: c.save == SaveStatus.saving || c.save == SaveStatus.checking,
            dense: true,
            expand: true,
            onPressed: c.busy ? null : () => ctl.save(id),
          );
    final labels = ['Yoqdi', 'Yoqmadi', c.save == SaveStatus.failed ? 'Qayta saqlash' : 'Saqlash'];

    return LooklyCard(
      key: Key('candidate.$id'),
      padding: const EdgeInsets.all(AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (c.isSaved) ...[
                const Icon(Icons.bookmark_rounded, color: AtlasColors.accent, semanticLabel: 'Saqlangan'),
                const SizedBox(width: AtlasSpacing.xs),
              ],
              _ScoreBadge(score: o.score.round(), index: widget.index),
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
                    icon: _reasonIcon(i < codes.length ? codes[i] : null, cold: widget.cold),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AtlasSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
            child: Text(
              explanation ?? 'Bu obraz ob-havo, tadbir va uslubingizga qarab tanlandi.',
              key: Key('candidate.$id.explanation'),
              maxLines: _why ? null : 3,
              overflow: _why ? null : TextOverflow.ellipsis,
              style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary, fontSize: 15, height: 1.4),
            ),
          ),
          _WhyLink(key: Key('candidate.$id.why'), open: _why, onTap: () => setState(() => _why = !_why)),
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
    required IconData icon,
    required IconData selectedIcon,
    required bool selected,
    required VoidCallback? onPressed,
  }) => LooklyPillButton(
    tapKey: key,
    label: label,
    icon: selected ? selectedIcon : icon,
    filled: false,
    selected: selected,
    dense: true,
    expand: true,
    onPressed: onPressed,
  );
}

/// The icon of a reason by its code (the label is the server's text).
IconData _reasonIcon(String? code, {required bool cold}) => switch (code) {
  'weather' => cold ? Icons.ac_unit_rounded : Icons.wb_sunny_outlined,
  'warm_layers' => Icons.layers_outlined,
  'rain_ready' => Icons.umbrella_outlined,
  'snow_ready' => Icons.ac_unit_rounded,
  'wind_ready' => Icons.air_rounded,
  'occasion' => Icons.event_outlined,
  'color_harmony' || 'neutral_balance' || 'color_profile' => Icons.auto_awesome_outlined,
  'style_match' => Icons.style_outlined,
  'preference' => Icons.favorite_border_rounded,
  _ => Icons.check_rounded,
};

/// The clothes on cut-out tiles: up to four across; more scroll sideways.
/// Each tile is read as "Palto, tashqi kiyim".
class _Tiles extends StatelessWidget {
  const _Tiles({required this.candidate});
  final OutfitGenerateResponseOutfitsInner candidate;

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
              final name = WardrobeLabels.subcategory(item.subcategory.text ?? item.category);
              final role = OutfitLabels.role(item.layeringRole.name);
              return Semantics(
                label: role.isEmpty ? name : '$name, ${role.toLowerCase()}',
                excludeSemantics: true,
                child: ClipRRect(
                  borderRadius: AtlasRadii.field,
                  child: ColoredBox(
                    color: AtlasColors.cutout,
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: GeneratedItemImage(itemId: item.id, imageUrl: item.imageUrl.text, fit: BoxFit.contain),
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
  const _ScoreBadge({required this.score, required this.index});
  final int score;

  /// Read first ("1-variant, moslik 86 foiz"): the card has no visible title.
  final int? index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: index == null ? 'Moslik $score foiz' : '$index-variant, moslik $score foiz',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
        decoration: BoxDecoration(
          gradient: AtlasColors.violetCard,
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          boxShadow: AtlasShadows.lift,
        ),
        child: Text(
          '$score% mos',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: AtlasColors.onAccent, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _Reason extends StatelessWidget {
  const _Reason({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 6),
      decoration: BoxDecoration(color: AtlasColors.accentSoft, borderRadius: BorderRadius.circular(AtlasRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AtlasColors.accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: AtlasColors.accentStrong, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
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
    final label = open ? 'Qisqaroq' : 'Nega aynan shu?';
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
                        ?.copyWith(color: AtlasColors.accent, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xxs),
                Icon(
                  open ? Icons.expand_less_rounded : Icons.chevron_right_rounded,
                  color: AtlasColors.accent,
                  size: 24,
                ),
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
      return Text('Saqlanganligi tekshirilmoqda…', key: Key('candidate.$tempId.status'), style: text.bodySmall);
    }
    if (c.save == SaveStatus.unknown) {
      return Container(
        key: Key('candidate.$tempId.unknown'),
        padding: const EdgeInsets.all(AtlasSpacing.sm),
        margin: const EdgeInsets.only(bottom: AtlasSpacing.xs),
        decoration: const BoxDecoration(color: AtlasColors.warningSoft, borderRadius: AtlasRadii.field),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Saqlash holati noma’lum: javob kelmadi, server uni saqlagan bo‘lishi mumkin. '
              '“Saqlanganlar”ni tekshiring.',
              style: TextStyle(color: AtlasColors.warning),
            ),
            Wrap(
              spacing: AtlasSpacing.xs,
              children: [
                TextButton(
                  key: Key('candidate.$tempId.recheck'),
                  onPressed: () => ctl.recheck(tempId),
                  child: const Text('Qayta tekshirish'),
                ),
                TextButton(
                  key: Key('candidate.$tempId.openSaved'),
                  onPressed: () => ref.read(outfitsTabProvider.notifier).show(OutfitsTab.saved),
                  child: const Text('Saqlanganlar'),
                ),
                TextButton(
                  key: Key('candidate.$tempId.saveAgain'),
                  onPressed: () => _confirmSaveAgain(context, ctl),
                  child: const Text('Yana saqlash'),
                ),
              ],
            ),
          ],
        ),
      );
    }
    final message = switch (c) {
      CandidateState(save: SaveStatus.failed) => c.failure?.userMessage ?? 'Saqlab bo‘lmadi.',
      CandidateState(feedbackFailed: true) => 'Fikr yuborilmadi. Qayta bosib ko‘ring.',
      CandidateState(feedback: OutfitFeedback.liked) =>
        'Fikringiz saqlandi — shunga o‘xshashlarni ko‘proq tavsiya qilamiz.',
      CandidateState(feedback: OutfitFeedback.disliked) =>
        'Fikringiz saqlandi — bunday kombinatsiyani kamroq tavsiya qilamiz.',
      CandidateState(isSaved: true) => 'Saqlandi.',
      _ => null,
    };
    if (message == null) return const SizedBox.shrink();
    final error = c.save == SaveStatus.failed || c.feedbackFailed;
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasSpacing.xs),
      child: Text(
        message,
        key: Key('candidate.$tempId.status'),
        style: text.bodySmall?.copyWith(color: error ? AtlasColors.error : AtlasColors.textSecondary),
      ),
    );
  }

  Future<void> _confirmSaveAgain(BuildContext context, GenerateController ctl) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Yana saqlaysizmi?'),
        content: const Text(
          'Oldingi saqlash serverda bajarilgan bo‘lishi mumkin. Yana saqlash ikkinchi nusxani yaratishi mumkin.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Bekor qilish')),
          TextButton(
            key: const Key('candidate.confirmSaveAgain'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yana saqlash'),
          ),
        ],
      ),
    );
    if (ok == true) await ctl.saveAgain(tempId);
  }
}
