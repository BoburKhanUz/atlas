import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai_report/domain/ai_report.dart';
import '../../../core/ai_report/presentation/ai_report_sheet.dart';
import '../../../core/catalog/outfit_labels.dart';
import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/weather_visuals.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/lookly_bottom_bar.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/outfit_composition.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/outfit.dart';
import '../domain/outfit_share.dart';
import '../providers.dart';
import 'outfit_detail_controller.dart';
import 'outfit_images.dart';
import 'wear_today_button.dart';

/// A stored outfit (owner's canvas, 2026-12-30): its clothes as one picture,
/// its name, what it is for and the weather, why it fits, and each garment,
/// which opens its own page. Saving and sharing are at the top, the rest
/// ("Yana") in a sheet; "Bugun kiydim" is pinned at the bottom.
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
        // The scaffold's own bar, so that messages stand above the button.
        bottomNavigationBar: outfit == null
            ? null
            : LooklyBottomBar(
                child: WearTodayButton(
                  outfitId: outfit.isSaved ? outfit.id : null,
                  disabled: locked,
                  save: () async {
                    await c.setSaved(saved: true);
                    return context.mounted && (ref.read(provider).outfit?.isSaved ?? false) ? id : null;
                  },
                ),
              ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                backKey: const Key('outfitDetail.back'),
                onBack: busy ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.outfits),
                actions: [
                  if (outfit != null) ...[
                    RoundIconButton(
                      key: const Key('outfitDetail.toggleSave'),
                      glyph: outfit.isSaved ? LucideGlyph.bookmarkFilled : LucideGlyph.bookmark,
                      label: outfit.isSaved ? context.l10n.outfitUnsave : context.l10n.commonSave,
                      color: outfit.isSaved ? context.palette.accent : null,
                      loading: running == OutfitAction.save || running == OutfitAction.unsave,
                      onPressed: locked ? null : () => c.setSaved(saved: !outfit.isSaved),
                    ),
                    // Only an outfit with a photo of at least one item has a
                    // picture to share.
                    if (OutfitShare.of(outfit) != null)
                      RoundIconButton(
                        key: const Key('outfitDetail.share'),
                        glyph: LucideGlyph.share,
                        label: context.l10n.outfitShare,
                        loading: sharing,
                        onPressed: locked ? null : () => ref.read(share.notifier).share(outfit),
                      ),
                    RoundIconButton(
                      key: const Key('outfitDetail.more'),
                      glyph: LucideGlyph.ellipsis,
                      label: context.l10n.commonMore,
                      loading: running == OutfitAction.rename || running == OutfitAction.delete,
                      onPressed: locked ? null : () => _more(context, c, s),
                    ),
                  ],
                ],
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _more(BuildContext context, OutfitDetailController c, OutfitDetailState s) {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    Future<void> feedback(OutfitFeedback kind) async {
      final failure = await c.feedback(kind);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            failure != null
                ? l.candidateFeedbackFailed
                : kind == OutfitFeedback.liked
                ? l.candidateFeedbackLiked
                : l.candidateFeedbackDisliked,
          ),
        ),
      );
    }

    return showActionSheet(context, [
      SheetAction(
        key: const Key('outfitDetail.like'),
        glyph: LucideGlyph.thumbsUp,
        label: l.candidateLike,
        selected: s.feedback == OutfitFeedback.liked,
        onTap: () => unawaited(feedback(OutfitFeedback.liked)),
      ),
      SheetAction(
        key: const Key('outfitDetail.dislike'),
        glyph: LucideGlyph.thumbsDown,
        label: l.candidateDislike,
        selected: s.feedback == OutfitFeedback.disliked,
        onTap: () => unawaited(feedback(OutfitFeedback.disliked)),
      ),
      // Only the stylist's own text, as the server marked it at save.
      if (s.outfit case final outfit? when outfit.explanation != null && outfit.explanationByStylist)
        SheetAction(
          key: Key(outfit.reported ? 'outfitDetail.why.reported' : 'outfitDetail.why.report'),
          glyph: LucideGlyph.flag,
          label: outfit.reported ? l.aiReportDone : l.aiReportTitle,
          selected: outfit.reported,
          onTap: () {
            if (!outfit.reported && context.mounted) unawaited(_report(context, c, outfit.id));
          },
        ),
      SheetAction(
        key: const Key('outfitDetail.rename'),
        glyph: LucideGlyph.pencil,
        label: l.outfitRename,
        onTap: () {
          if (context.mounted) unawaited(_rename(context, c, s.outfit?.name));
        },
      ),
      SheetAction(
        key: const Key('outfitDetail.delete'),
        glyph: LucideGlyph.trash,
        label: l.commonDelete,
        danger: true,
        onTap: () {
          if (context.mounted) unawaited(_delete(context, c));
        },
      ),
    ]);
  }

  /// Reporting the stylist's explanation; found gone, the outfit is read
  /// again.
  Future<void> _report(BuildContext context, OutfitDetailController c, String id) async {
    final outcome = await showAiReportSheet(context, AiReportTarget.savedOutfit(id));
    switch (outcome) {
      case AiReportOutcome.sent:
        c.explanationReported();
      case AiReportOutcome.gone:
        await c.explanationGone();
      case null:
        break;
    }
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

class _Details extends StatelessWidget {
  const _Details({required this.outfit, required this.onExpired, required this.onOpenItem});
  final OutfitDetail outfit;
  final VoidCallback onExpired;

  /// Null while a change is sent (the page stays as it is).
  final void Function(String itemId)? onOpenItem;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final snapshot = outfit.weatherSnapshot;
    final t = snapshot.temperature;
    final condition = snapshot.condition;
    // A screen reader hears the degrees in words ("minus 4 daraja").
    String about({required bool spoken}) => [
      if (outfit.occasion case final o?)
        o == 'casual' ? OutfitLabels.occasion(o) : context.l10n.outfitFor(OutfitLabels.occasion(o)),
      if (t != null) spoken ? spokenTemperature(t) : '${t.round()}°',
      if (condition != null) OutfitLabels.condition(condition).toLowerCase(),
    ].join(', ');
    final line = about(spoken: false);
    final why = [
      for (final (i, r) in outfit.reasons.indexed) ('outfitDetail.reason.$i', r),
      if (outfit.explanation case final e?) ('outfitDetail.why', e),
    ];
    String nameOf(OutfitDetailItem i) => WardrobeLabels.subcategory(i.item.subcategory ?? i.item.category);
    Widget picture(OutfitDetailItem i) =>
        StoredItemImage(image: i.item.coverImage, onExpired: onExpired, fit: BoxFit.contain);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 14, AtlasSpacing.screen, AtlasSpacing.md),
      children: [
        OutfitComposition(
          height: 290,
          scale: 1.05,
          radius: 24,
          semanticLabel: outfit.items.map(nameOf).join(', '),
          pieces: [
            for (final i in outfit.items)
              OutfitPiece(place: OutfitPlace.of(i.role ?? i.item.category), picture: picture(i)),
          ],
        ),
        const SizedBox(height: AtlasSpacing.md),
        Semantics(
          header: true,
          child: Text(
            outfit.name ?? context.l10n.outfitUnnamed,
            key: const Key('outfitDetail.name'),
            style: text.headlineMedium?.copyWith(fontSize: 24, letterSpacing: -0.48),
          ),
        ),
        if (line.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            line,
            key: const Key('outfitDetail.about'),
            semanticsLabel: about(spoken: true),
            style: text.bodyMedium?.copyWith(fontSize: 14),
          ),
        ],
        if (why.isNotEmpty) ...[
          const SizedBox(height: AtlasSpacing.md),
          for (final (i, (key, r)) in why.indexed)
            Padding(
              key: Key(key),
              padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LucideIcon(LucideGlyph.check, size: 20, stroke: 2.6, color: context.palette.success),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r, style: text.bodyLarge?.copyWith(fontSize: 15, height: 1.4))),
                ],
              ),
            ),
        ],
        const SizedBox(height: AtlasSpacing.md),
        // Every item of the outfit was deleted from the wardrobe (the
        // outfit's items go with them).
        if (outfit.items.isEmpty)
          Text(
            context.l10n.outfitClothesGone,
            key: const Key('outfitDetail.noItems'),
            style: text.bodyMedium?.copyWith(fontSize: 14),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              const gap = AtlasSpacing.xs;
              final across = MediaQuery.textScalerOf(context).scale(13) > 18 ? 2 : 4;
              final width = (box.maxWidth - gap * (across - 1)) / across;
              return Wrap(
                spacing: gap,
                runSpacing: AtlasSpacing.sm,
                children: [
                  for (final i in outfit.items)
                    SizedBox(
                      width: width,
                      child: _Garment(
                        key: Key('outfitDetail.item.${i.item.id}'),
                        name: nameOf(i),
                        picture: picture(i),
                        onTap: onOpenItem == null ? null : () => onOpenItem!(i.item.id),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// One garment under the picture: its photo and its name; opens its page.
class _Garment extends StatelessWidget {
  const _Garment({super.key, required this.name, required this.picture, required this.onTap});
  final String name;
  final Widget picture;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: name,
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: AtlasRadii.control,
      onTap: onTap,
      child: Column(
        children: [
          Container(
            height: 74,
            alignment: Alignment.center,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: context.palette.cutout, borderRadius: AtlasRadii.control),
            padding: const EdgeInsets.all(AtlasSpacing.xs),
            child: picture,
          ),
          const SizedBox(height: 6),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: context.palette.textPrimary),
          ),
        ],
      ),
    ),
  );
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
