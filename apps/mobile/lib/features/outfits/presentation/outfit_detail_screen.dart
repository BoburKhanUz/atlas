import 'dart:async';
import 'dart:math' as math;

import 'package:atlas_api/atlas_api.dart' show OutfitDetail, OutfitDetailItem;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/stylist_avatar.dart';
import '../../wardrobe/presentation/wardrobe_labels.dart';
import '../providers.dart';
import 'outfit_detail_controller.dart';
import 'outfit_images.dart';
import 'outfit_labels.dart';

/// The icon of an occasion's chip (the mockup's briefcase for "Ish").
LucideGlyph occasionGlyph(String occasion) => switch (occasion) {
  'work' => LucideGlyph.briefcase,
  'wedding' => LucideGlyph.gem,
  'date' => LucideGlyph.heart,
  'travel' => LucideGlyph.plane,
  'casual' => LucideGlyph.shirt,
  _ => LucideGlyph.calendar,
};

/// The icon of the weather chip for the backend's canonical condition.
LucideGlyph weatherGlyph(String? condition) => switch (condition) {
  'clear' => LucideGlyph.sun,
  'partly_cloudy' => LucideGlyph.cloudSun,
  'cloudy' => LucideGlyph.cloud,
  'rain' => LucideGlyph.cloudRain,
  'thunderstorm' => LucideGlyph.cloudLightning,
  'snow' => LucideGlyph.snowflake,
  'fog' => LucideGlyph.cloudFog,
  _ => LucideGlyph.thermometer,
};

/// A stored outfit (the owner's mockup `design/m5-outfit-detail.png`): its
/// name, what it is for, the weather and the match; its clothes, each opening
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
        messenger.showSnackBar(const SnackBar(content: Text('Obraz o‘chirildi')));
        if (context.canPop()) context.pop();
      } else if (next.$1 == OutfitDetailStatus.notFound) {
        messenger.showSnackBar(const SnackBar(content: Text('Obraz topilmadi — u o‘chirilgan.')));
        if (context.canPop()) context.pop();
      } else if (next.$1 == OutfitDetailStatus.ready && next.$2 != null && next.$2 != prev?.$2) {
        messenger.showSnackBar(SnackBar(content: Text(next.$2!.userMessage)));
      }
    });
    final outfit = s.outfit;
    final running = s.running;
    final busy = running != null;

    final Widget body;
    if (s.status == OutfitDetailStatus.loading) {
      body = const LoadingView();
    } else if (outfit == null) {
      body = s.failure is NoNetworkFailure
          ? OfflineStateView(onRetry: c.reload)
          : ErrorStateView(message: s.failure?.userMessage ?? 'Yuklab bo‘lmadi.', onRetry: c.reload);
    } else {
      body = _Details(
        outfit: outfit,
        onExpired: c.refreshImages,
        // The garment may be corrected or deleted on its page: the outfit is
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
        backgroundColor: AtlasColors.background,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _Header(
                  loaded: outfit != null,
                  running: running,
                  onBack: busy ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.outfits),
                  onRename: busy || outfit == null ? null : () => _rename(context, c, outfit.name),
                  onDelete: busy ? null : () => _delete(context, c),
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
                    child: _SaveButton(
                      saved: outfit.isSaved,
                      loading: running == OutfitAction.save || running == OutfitAction.unsave,
                      onPressed: busy ? null : () => c.setSaved(saved: !outfit.isSaved),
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
      backgroundColor: AtlasColors.surface,
      barrierColor: AtlasColors.ink.withValues(alpha: 0.4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _RenameSheet(initial: current ?? ''),
    );
    if (name != null) await c.rename(name);
  }

  Future<void> _delete(BuildContext context, OutfitDetailController c) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: AtlasColors.ink.withValues(alpha: 0.4),
      builder: (_) => const LooklyConfirmDialog(
        title: 'Obrazni o‘chirasizmi?',
        message: 'Kiyimlaringiz garderobda qoladi; faqat shu obraz o‘chadi.',
        confirmLabel: 'O‘chirish',
        confirmKey: Key('outfitDetail.confirmDelete'),
        destructive: true,
      ),
    );
    if (ok == true) await c.delete();
  }
}

/// "Saqlanganlardan olish" / "Saqlash", the white pill pinned at the bottom.
/// The bookmark goes when it would leave "Saqlanganlardan" no room on one
/// line (a narrow phone at large text): a word is never split.
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.saved, required this.loading, required this.onPressed});
  final bool saved;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = saved ? 'Saqlanganlardan olish' : 'Saqlash';
    return LayoutBuilder(
      builder: (context, box) {
        final style = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 16);
        var word = 0.0;
        for (final w in label.split(' ')) {
          final p = TextPainter(
            text: TextSpan(text: w, style: style),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          word = math.max(word, p.width);
          p.dispose();
        }
        // The pill's sides (20 each), the icon (22) and the gap after it (8).
        final roomWithIcon = box.maxWidth - 2 * 20 - 22 - AtlasSpacing.xs - 1;
        return LooklyPillButton(
          key: const Key('outfitDetail.toggleSave'),
          label: label,
          glyph: word <= roomWithIcon ? (saved ? LucideGlyph.bookmarkMinus : LucideGlyph.bookmarkPlus) : null,
          filled: false,
          expand: true,
          loading: loading,
          onPressed: onPressed,
        );
      },
    );
  }
}

/// Back on the left, "Obraz" centred, rename and delete on the right (the
/// item page's round frosted buttons); the action running shows its spinner.
class _Header extends StatelessWidget {
  const _Header({
    required this.loaded,
    required this.running,
    required this.onBack,
    required this.onRename,
    required this.onDelete,
  });

  final bool loaded;
  final OutfitAction? running;
  final VoidCallback? onBack;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  /// Each side as wide as the two buttons on the right, so the title is
  /// centred on the screen.
  static const _side = 48.0 * 2 + AtlasSpacing.xs;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The circles line up with the content (a 44 pt circle in each 48 pt target).
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.xxs, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          SizedBox(
            width: _side,
            child: Align(
              alignment: Alignment.centerLeft,
              child: RoundIconButton(
                key: const Key('outfitDetail.back'),
                glyph: LucideGlyph.chevronLeft,
                label: 'Orqaga',
                onPressed: onBack,
              ),
            ),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Obraz',
                  maxLines: 1,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 20),
                ),
              ),
            ),
          ),
          SizedBox(
            width: _side,
            child: loaded
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      RoundIconButton(
                        key: const Key('outfitDetail.rename'),
                        glyph: LucideGlyph.pencil,
                        label: 'Nomlash',
                        loading: running == OutfitAction.rename,
                        onPressed: onRename,
                      ),
                      const SizedBox(width: AtlasSpacing.xs),
                      RoundIconButton(
                        key: const Key('outfitDetail.delete'),
                        glyph: LucideGlyph.trash,
                        label: 'O‘chirish',
                        color: AtlasColors.error,
                        loading: running == OutfitAction.delete,
                        onPressed: onDelete,
                      ),
                    ],
                  )
                : null,
          ),
        ],
      ),
    );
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
    final weather = OutfitLabels.snapshot(outfit.weatherSnapshot);
    final snapshot = outfit.weatherSnapshot.isMap ? outfit.weatherSnapshot.asMap : const <Object?, Object?>{};
    final condition = snapshot['condition'];
    final reasons = outfit.reasons.toList();
    final explanation = outfit.explanation;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.md),
      children: [
        FittedTitle(
          outfit.name ?? 'Nomsiz obraz',
          key: const Key('outfitDetail.name'),
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 30),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Wrap(
          spacing: AtlasSpacing.xs,
          runSpacing: AtlasSpacing.xs,
          children: [
            if (outfit.occasion case final o?)
              _Chip(
                key: const Key('outfitDetail.chip.occasion'),
                glyph: occasionGlyph(o),
                label: OutfitLabels.occasion(o),
              ),
            if (weather != null)
              _Chip(
                key: const Key('outfitDetail.chip.weather'),
                glyph: weatherGlyph(condition is String ? condition : null),
                label: weather,
                semanticLabel: 'Ob-havo: $weather',
              ),
            if (outfit.score case final score?)
              _Chip(
                key: const Key('outfitDetail.chip.score'),
                glyph: LucideGlyph.sparkles,
                label: 'Moslik $score%',
                semanticLabel: 'Moslik $score foiz',
              ),
          ],
        ),
        const SizedBox(height: AtlasSpacing.md),
        LooklyCard(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.sm, AtlasSpacing.md, AtlasSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _CardTitle(glyph: LucideGlyph.shirt, label: 'Kiyimlar'),
              const SizedBox(height: AtlasSpacing.xs),
              for (final (i, item) in outfit.items.indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 1, color: AtlasColors.hairline),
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
                          'Nega mos?',
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AtlasColors.ink,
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
                        const LucideIcon(LucideGlyph.check, size: 22, color: AtlasColors.accentBright),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(
                          child: Text(r, style: text.bodyLarge?.copyWith(color: AtlasColors.ink)),
                        ),
                      ],
                    ),
                  ),
                if (reasons.isNotEmpty && explanation != null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AtlasSpacing.sm),
                    child: Divider(height: 1, thickness: 1, color: AtlasColors.hairline),
                  ),
                if (explanation != null)
                  Text(explanation, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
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
        LucideIcon(glyph, size: 24, color: AtlasColors.accent),
        const SizedBox(width: AtlasSpacing.xs),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 20),
            ),
          ),
        ),
      ],
    );
  }
}

/// One garment: its photo on the cut-out colour, its name, what it is in
/// the outfit and its colours; the whole row opens the garment's page.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.onExpired, required this.onTap});
  final OutfitDetailItem item;
  final VoidCallback onExpired;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final garment = item.item;
    final name = WardrobeLabels.subcategory(garment.subcategory.text ?? garment.category);
    final line = [
      OutfitLabels.role(item.role.text),
      garment.colors.map(WardrobeLabels.color).join(', '),
    ].where((x) => x.isNotEmpty).join(' · ');
    return Semantics(
      key: Key('outfitDetail.item.${garment.id}'),
      button: true,
      enabled: onTap != null,
      label: line.isEmpty ? name : '$name, $line',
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
                    color: AtlasColors.cutout,
                    child: SizedBox.square(
                      dimension: 64,
                      child: Padding(
                        padding: const EdgeInsets.all(AtlasSpacing.xxs),
                        child: StoredItemImage(
                          image: garment.images.where((im) => im.isPrimary).firstOrNull ?? garment.images.firstOrNull,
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
                          color: AtlasColors.ink,
                          fontSize: 17,
                        ),
                      ),
                      if (line.isNotEmpty)
                        Text(line, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xs),
                const LucideIcon(LucideGlyph.chevronRight, size: 20, color: AtlasColors.textSecondary),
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
          color: AtlasColors.surface.withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          border: Border.all(color: AtlasColors.surface, width: 1.5),
          boxShadow: AtlasShadows.tile,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LucideIcon(glyph, size: 18, color: AtlasColors.accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.ink, fontSize: 14),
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
                  'Obraz nomi',
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AtlasColors.ink,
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
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                buildCounter: (context, {required currentLength, required isFocused, maxLength}) => Text(
                  '$currentLength / $maxLength',
                  style: text.bodySmall?.copyWith(color: AtlasColors.textSecondary),
                ),
                decoration: const InputDecoration(
                  hintText: 'Masalan: Juma kuni ofis',
                  filled: true,
                  fillColor: AtlasColors.lilac,
                  border: OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AtlasRadii.control,
                    borderSide: BorderSide(color: AtlasColors.accentBright, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: AtlasSpacing.sm),
              LooklyPillButton(
                tapKey: const Key('outfitDetail.nameSave'),
                label: 'Saqlash',
                expand: true,
                onPressed: valid ? () => Navigator.pop(context, _text.text) : null,
              ),
              const SizedBox(height: AtlasSpacing.xs),
              LooklyPillButton(
                tapKey: const Key('outfitDetail.nameCancel'),
                label: 'Bekor qilish',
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
