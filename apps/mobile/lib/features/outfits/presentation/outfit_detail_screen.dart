import 'dart:async';

import 'package:flutter/services.dart';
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
import '../../../core/network/api_failure.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/stylist_avatar.dart';
import '../domain/outfit.dart';
import '../domain/outfit_share.dart';
import '../providers.dart';
import 'outfit_detail_controller.dart';
import 'outfit_images.dart';

/// A stored outfit (the owner's mockup `design/m5-outfit-detail.png`): its
/// name, what it is for, the weather and the match; its items, each opening
/// its own page; why it fits; rename and delete at the top, save or unsave
/// pinned at the bottom.
class OutfitDetailScreen extends ConsumerWidget {
  const OutfitDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = outfitDetailControllerProvider(id);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    ref.listen(provider.select((x) => (x.status, x.failure)), (prev, next) {
      final messenger = ScaffoldMessenger.of(context);
      if (next.$1 == OutfitDetailStatus.deleted) {
        messenger.showSnackBar(SnackBar(content: Text(context.l10n.outfitDeleted)));
        if (context.canPop()) context.pop();
      } else if (next.$1 == OutfitDetailStatus.notFound) {
        messenger.showSnackBar(SnackBar(content: Text(context.l10n.outfitGone)));
        if (context.canPop()) context.pop();
      } else if (next.$1 == OutfitDetailStatus.ready && next.$2 != null && next.$2 != prev?.$2) {
        messenger.showSnackBar(SnackBar(content: Text(next.$2!.userMessage)));
      }
    });
    final share = outfitShareControllerProvider(id);
    ref.listen(share.select((x) => x.messageId), (prev, next) {
      final message = ref.read(share).message;
      if (next != prev && message != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    });
    final outfit = s.outfit;
    final running = s.running;
    final busy = running != null;
    // While the picture is made, the outfit's other actions wait (a rename
    // or a delete would change what is being shared); back still works.
    final sharing = ref.watch(share.select((x) => x.busy));
    final locked = busy || sharing;

    final Widget body;
    if (s.status == OutfitDetailStatus.loading) {
      body = const LoadingView();
    } else if (outfit == null) {
      body = s.failure is NoNetworkFailure
          ? OfflineStateView(onRetry: c.reload)
          : ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.reload);
    } else {
      body = _Details(
        outfit: outfit,
        onExpired: c.refreshImages,
        onReported: c.explanationReported,
        onReportGone: () => unawaited(c.explanationGone()),
        // The item may be corrected or deleted on its page: the outfit is
        // read again on the way back (it stays on screen meanwhile).
        onOpenItem: busy
            ? null
            : (itemId) async {
                await context.push(AtlasRoutes.wardrobeItem(itemId));
                unawaited(c.reload());
              },
      );
    }

    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                LooklyTopBar(
                  title: context.l10n.outfitTitle,
                  backKey: const Key('outfitDetail.back'),
                  onBack: busy ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.outfits),
                  actionSlots: 2,
                  actions: [
                    if (outfit != null) ...[
                      RoundIconButton(
                        key: const Key('outfitDetail.rename'),
                        glyph: LucideGlyph.pencil,
                        label: context.l10n.outfitRename,
                        loading: running == OutfitAction.rename,
                        onPressed: locked ? null : () => _rename(context, c, outfit.name),
                      ),
                      RoundIconButton(
                        key: const Key('outfitDetail.delete'),
                        glyph: LucideGlyph.trash,
                        label: context.l10n.commonDelete,
                        color: context.palette.error,
                        loading: running == OutfitAction.delete,
                        onPressed: locked ? null : () => _delete(context, c),
                      ),
                    ],
                  ],
                ),
                // Content scrolled up fades out under the header, never cut hard.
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
                if (outfit != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AtlasSpacing.screen,
                      AtlasSpacing.xs,
                      AtlasSpacing.screen,
                      AtlasSpacing.sm + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Only a saved outfit goes on the calendar.
                        if (outfit.isSaved) ...[
                          _TodayWornButton(outfitId: outfit.id, disabled: locked),
                          const SizedBox(height: AtlasSpacing.xs),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: _SaveButton(
                                saved: outfit.isSaved,
                                loading: running == OutfitAction.save || running == OutfitAction.unsave,
                                onPressed: locked ? null : () => c.setSaved(saved: !outfit.isSaved),
                              ),
                            ),
                            // Only an outfit with a photo of at least one item
                            // has a picture to share.
                            if (OutfitShare.of(outfit) != null) ...[
                              const SizedBox(width: AtlasSpacing.xs),
                              RoundIconButton(
                                key: const Key('outfitDetail.share'),
                                glyph: LucideGlyph.share,
                                label: context.l10n.outfitShare,
                                loading: sharing,
                                onPressed: locked ? null : () => ref.read(share.notifier).share(outfit),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context, OutfitDetailController c, String? current) async {
    final name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.palette.surface,
      barrierColor: context.palette.scrim,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _RenameSheet(initial: current ?? ''),
    );
    if (name != null) await c.rename(name);
  }

  Future<void> _delete(BuildContext context, OutfitDetailController c) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.scrim,
      builder: (_) => LooklyConfirmDialog(
        title: context.l10n.outfitDeleteTitle,
        message: context.l10n.outfitDeleteMessage,
        confirmLabel: context.l10n.commonDelete,
        confirmKey: const Key('outfitDetail.confirmDelete'),
        destructive: true,
      ),
    );
    if (ok == true) await c.delete();
  }
}

/// "Bugun kiydim": puts the outfit on today as worn (replacing another
/// outfit planned for today); "Bugun kiyildi" when it is, and a tap takes
/// the mark back (the outfit stays planned for today).
class _TodayWornButton extends ConsumerWidget {
  const _TodayWornButton({required this.outfitId, required this.disabled});
  final String outfitId;

  /// Another change of the outfit is being sent.
  final bool disabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = todayWornProvider(outfitId);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    final worn = c.wornToday;
    final label = worn ? context.l10n.outfitWornToday : context.l10n.outfitWearToday;
    return PillWholeWords(
      label: label,
      child: LooklyPillButton(
        key: const Key('outfitDetail.wornToday'),
        label: label,
        semanticLabel: worn ? context.l10n.outfitWornTodayRemove : null,
        glyph: LucideGlyph.circleCheck,
        selected: worn,
        expand: true,
        loading: s.busy,
        onPressed: disabled || s.busy || s.locked
            ? null
            : () async {
                final messenger = ScaffoldMessenger.of(context);
                final router = GoRouter.of(context);
                final l = context.l10n;
                final failure = await c.toggle();
                if (failure != null) {
                  // Premium-only (B11): the paywall while payments are on.
                  final offer = failure.needsPremium && ref.read(premiumOfferProvider);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(failure.userMessage),
                      action: offer
                          ? SnackBarAction(
                              key: const Key('outfitDetail.premium'),
                              label: l.premiumSeeOffer,
                              onPressed: () => router.push(AtlasRoutes.premium),
                            )
                          : null,
                    ),
                  );
                } else {
                  unawaited(HapticFeedback.mediumImpact());
                  messenger.showSnackBar(SnackBar(content: Text(worn ? l.outfitMarkRemoved : l.outfitMarkedWorn)));
                }
              },
      ),
    );
  }
}

/// "Saqlanganlardan olish" / "Saqlash", the white pill pinned at the bottom.
/// On a narrow phone at large text the label's type shrinks just enough for
/// "Saqlanganlardan" to stay whole beside the bookmark or the spinner.
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saved, required this.loading, required this.onPressed});
  final bool saved;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = saved ? context.l10n.outfitUnsave : context.l10n.commonSave;
    return PillWholeWords(
      label: label,
      child: LooklyPillButton(
        key: const Key('outfitDetail.toggleSave'),
        label: label,
        glyph: saved ? LucideGlyph.bookmarkMinus : LucideGlyph.bookmarkPlus,
        filled: false,
        expand: true,
        loading: loading,
        onPressed: onPressed,
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({
    required this.outfit,
    required this.onExpired,
    required this.onOpenItem,
    required this.onReported,
    required this.onReportGone,
  });
  final OutfitDetail outfit;
  final VoidCallback onExpired;

  /// The user reported the stylist's explanation.
  final VoidCallback onReported;

  /// A report found the explanation gone: the outfit is read again.
  final VoidCallback onReportGone;

  /// Null while a change is sent (the page stays as it is).
  final void Function(String itemId)? onOpenItem;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final snapshot = outfit.weatherSnapshot;
    final weather = OutfitLabels.snapshot(temperature: snapshot.temperature, condition: snapshot.condition);
    final reasons = outfit.reasons;
    final explanation = outfit.explanation;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.md),
      children: [
        FittedTitle(
          outfit.name ?? context.l10n.outfitUnnamed,
          key: const Key('outfitDetail.name'),
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 30),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Wrap(
          spacing: AtlasSpacing.xs,
          runSpacing: AtlasSpacing.xs,
          children: [
            if (outfit.occasion case final o?)
              _Chip(
                key: const Key('outfitDetail.chip.occasion'),
                glyph: OutfitLabels.occasionGlyph(o),
                label: OutfitLabels.occasion(o),
              ),
            if (weather != null)
              _Chip(
                key: const Key('outfitDetail.chip.weather'),
                glyph: OutfitLabels.weatherGlyph(snapshot.condition),
                label: weather,
                semanticLabel: context.l10n.outfitWeather(
                  OutfitLabels.spokenSnapshot(temperature: snapshot.temperature, condition: snapshot.condition) ??
                      weather,
                ),
              ),
            if (outfit.score case final score?)
              _Chip(
                key: const Key('outfitDetail.chip.score'),
                glyph: LucideGlyph.sparkles,
                label: context.l10n.outfitMatch(score),
                semanticLabel: context.l10n.outfitMatchSpoken(score),
              ),
          ],
        ),
        const SizedBox(height: AtlasSpacing.md),
        LooklyCard(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.sm, AtlasSpacing.md, AtlasSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardTitle(glyph: LucideGlyph.shirt, label: context.l10n.outfitClothes),
              const SizedBox(height: AtlasSpacing.xs),
              // Every item of the outfit was deleted from the wardrobe (the
              // outfit's items go with them).
              if (outfit.items.isEmpty)
                Padding(
                  key: const Key('outfitDetail.noItems'),
                  padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
                  child: Text(
                    context.l10n.outfitClothesGone,
                    style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                  ),
                ),
              for (final (i, item) in outfit.items.indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: context.palette.hairline),
                _ItemRow(
                  item: item,
                  onExpired: onExpired,
                  onTap: onOpenItem == null ? null : () => onOpenItem!(item.item.id),
                ),
              ],
            ],
          ),
        ),
        if (reasons.isNotEmpty || explanation != null) ...[
          const SizedBox(height: AtlasCards.gap),
          LooklyCard(
            key: const Key('outfitDetail.why'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const StylistAvatar(size: 40),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          context.l10n.outfitWhy,
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.palette.ink,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AtlasSpacing.sm),
                for (final r in reasons)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xxs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LucideIcon(LucideGlyph.check, size: 22, color: context.palette.accentVivid),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(
                          child: Text(r, style: text.bodyLarge?.copyWith(color: context.palette.ink)),
                        ),
                      ],
                    ),
                  ),
                if (reasons.isNotEmpty && explanation != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.sm),
                    child: Divider(height: 1, thickness: 1, color: context.palette.hairline),
                  ),
                if (explanation != null)
                  Text(explanation, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
                // Only the stylist's own text, as the server marked it at save.
                if (explanation != null && outfit.explanationByStylist)
                  Padding(
                    padding: const EdgeInsets.only(top: AtlasSpacing.xxs),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AiReportAction(
                        target: AiReportTarget.savedOutfit(outfit.id),
                        reported: outfit.reported,
                        keyPrefix: 'outfitDetail.why',
                        onSent: onReported,
                        onGone: onReportGone,
                      ),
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

/// A card's heading: a violet Lucide icon and the title.
class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.glyph, required this.label});
  final LucideGlyph glyph;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        LucideIcon(glyph, size: 24, color: context.palette.accent),
        const SizedBox(width: AtlasSpacing.xs),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
            ),
          ),
        ),
      ],
    );
  }
}

/// One item: its photo on the cut-out colour, its name, what it is in
/// the outfit and its colours; the whole row opens the item's page.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.onExpired, required this.onTap});
  final OutfitDetailItem item;
  final VoidCallback onExpired;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wardrobeItem = item.item;
    final name = WardrobeLabels.subcategory(wardrobeItem.subcategory ?? wardrobeItem.category);
    final parts = [
      OutfitLabels.role(item.role),
      wardrobeItem.colors.map(WardrobeLabels.color).join(', '),
    ].where((x) => x.isNotEmpty);
    final line = parts.join(' · ');
    return Semantics(
      key: Key('outfitDetail.item.${wardrobeItem.id}'),
      button: true,
      enabled: onTap != null,
      label: [name, ...parts].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AtlasRadii.field,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: AtlasRadii.field,
                  child: ColoredBox(
                    color: context.palette.cutout,
                    child: SizedBox.square(
                      dimension: 64,
                      child: Padding(
                        padding: const EdgeInsets.all(AtlasSpacing.xxs),
                        child: StoredItemImage(
                          image: wardrobeItem.coverImage,
                          onExpired: onExpired,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.palette.ink,
                          fontSize: 17,
                        ),
                      ),
                      if (line.isNotEmpty)
                        Text(line, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xs),
                LucideIcon(LucideGlyph.chevronRight, size: 20, color: context.palette.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small white pill with a violet icon (the mockup's "Ish", weather and
/// match), read as one label.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.glyph, required this.label, this.semanticLabel});
  final LucideGlyph glyph;
  final String label;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xs),
        decoration: BoxDecoration(
          color: context.palette.surface.withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          border: Border.all(color: context.palette.surface, width: 1.5),
          boxShadow: context.shadows.tile,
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
                    ?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Obraz nomi": the name in a lavender field with its count, "Saqlash"
/// (off while the name is empty) and "Bekor qilish". Pops the name to save.
class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.initial});
  final String initial;

  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final valid = OutfitName.valid(_text.text) != null;
    return Padding(
      // Above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  context.l10n.outfitNameLabel,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.palette.ink,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(height: AtlasSpacing.md),
              TextField(
                key: const Key('outfitDetail.nameField'),
                controller: _text,
                autofocus: true,
                maxLength: OutfitName.maxLength,
                onChanged: (_) => setState(() {}),
                // Not read aloud on every keystroke; the field itself tells
                // a screen reader its limit.
                buildCounter: (context, {required currentLength, required isFocused, maxLength}) => ExcludeSemantics(
                  child: Text(
                    '$currentLength / $maxLength',
                    style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                  ),
                ),
                decoration: InputDecoration(
                  hintText: context.l10n.outfitNameHint,
                  hintMaxLines: 2,
                  filled: true,
                  fillColor: context.palette.lilac,
                  border: const OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: AtlasRadii.control,
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AtlasRadii.control,
                    borderSide: BorderSide(color: context.palette.accentVivid, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: AtlasSpacing.sm),
              LooklyPillButton(
                tapKey: const Key('outfitDetail.nameSave'),
                label: context.l10n.commonSave,
                expand: true,
                onPressed: valid ? () => Navigator.pop(context, _text.text) : null,
              ),
              const SizedBox(height: AtlasSpacing.xs),
              LooklyPillButton(
                tapKey: const Key('outfitDetail.nameCancel'),
                label: context.l10n.commonCancel,
                filled: false,
                expand: true,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
