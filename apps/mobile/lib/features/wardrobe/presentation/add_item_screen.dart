import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../providers.dart';
import 'add_item_controller.dart';
import 'review_panel.dart';
import 'wardrobe_messages.dart';

/// Add a garment (the owner's mockup `design/m5-add-item.png`): camera or
/// gallery → prepared on the device → preview → upload (progress) →
/// analysing → the detected item, or a clear failure with Retry (same
/// upload) or "choose another photo".
class AddItemScreen extends ConsumerWidget {
  const AddItemScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(addItemControllerProvider);
    final c = ref.read(addItemControllerProvider.notifier);
    return PopScope(
      // Back while preparing just leaves (nothing was sent). Back while
      // uploading or analysing cancels first; the server may already have
      // stored the item, so the wardrobe reloads when this screen closes.
      canPop: !s.busy || s.phase == AddPhase.preparing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return c.closed();
        if (!s.busy) return;
        c.cancel();
        // Leave once the cancel has settled the state; never retried per
        // frame (a second back press tries again).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted && !ref.read(addItemControllerProvider).busy) Navigator.of(context).maybePop();
        });
      },
      child: Scaffold(
        backgroundColor: AtlasColors.background,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Header(),
                Expanded(
                  // Content scrolled up fades out under the header, never cut hard.
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [AtlasColors.sheenClear, AtlasColors.ink],
                      stops: [0, rect.height == 0 ? 0 : (AtlasSpacing.md / rect.height).clamp(0, 1)],
                    ).createShader(rect),
                    child: switch (s.phase) {
                      AddPhase.choose => _Choose(onPick: c.pick),
                      AddPhase.preparing => const Center(
                        child: _Padded(
                          child: _ProgressCard(key: Key('add.preparing'), label: 'Rasm tayyorlanmoqda…'),
                        ),
                      ),
                      AddPhase.preview ||
                      AddPhase.uploading ||
                      AddPhase.analysing ||
                      AddPhase.failed => _Upload(state: s),
                      AddPhase.completed || AddPhase.needsCorrection => _Success(state: s),
                      AddPhase.rejected => _Rejected(state: s, onAgain: c.reset),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round frosted back button and the title centred (the mockup's top).
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The circle lines up with the content (a 44 pt circle in a 48 pt target).
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.xxs, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          RoundIconButton(
            key: const Key('add.back'),
            glyph: LucideGlyph.chevronLeft,
            label: 'Orqaga',
            // Through the route, so a running upload is cancelled first. Opened on
            // its own (nothing below it), it cancels and goes to the wardrobe.
            onPressed: () {
              if (context.canPop()) {
                Navigator.of(context).maybePop();
                return;
              }
              final c = ProviderScope.containerOf(context).read(addItemControllerProvider.notifier);
              c.cancel();
              c.closed();
              context.go(AtlasRoutes.wardrobe);
            },
          ),
          Expanded(
            // Two lines rather than shortened on a narrow phone with large text.
            child: FittedTitle(
              'Kiyim qo‘shish',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          // Balances the back button, so the title sits in the middle.
          const SizedBox(width: kAtlasMinTouchTarget),
        ],
      ),
    );
  }
}

/// The screen's side padding.
class _Padded extends StatelessWidget {
  const _Padded({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
    child: child,
  );
}

/// A scrolling column with the screen's padding.
class _Scroll extends StatelessWidget {
  const _Scroll({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// A violet Lucide icon on a lavender rounded tile (the mockup's rows).
class _IconTile extends StatelessWidget {
  const _IconTile(this.glyph, {this.size = 44});
  final LucideGlyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(gradient: AtlasColors.iconTile, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Center(
        child: LucideIcon(glyph, size: size / 2, color: AtlasColors.accent),
      ),
    );
  }
}

class _Choose extends StatelessWidget {
  const _Choose({required this.onPick});
  final Future<void> Function(PhotoSource) onPick;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final note = text.bodySmall?.copyWith(color: AtlasColors.textSecondary);
    return LayoutBuilder(
      builder: (context, box) {
        // The illustration gives way so the two sources stay on screen without
        // scrolling: a share of the height that shrinks as the text grows, and
        // none at all when that share would be too small to read.
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final room = box.maxHeight * 0.3 / scale;
        return _Scroll(
          children: [
            // The approved intro illustration of photographing a shirt; its own
            // background is white, so it sits on a white card.
            if (room >= _minIllustration) ...[
              ExcludeSemantics(
                child: Container(
                  height: room,
                  decoration: const BoxDecoration(
                    color: AtlasColors.surface,
                    borderRadius: AtlasCards.shape,
                    boxShadow: AtlasShadows.tile,
                  ),
                  child: ClipRRect(
                    borderRadius: AtlasCards.shape,
                    child: Image.asset(
                      'assets/illustrations/intro_photo.webp',
                      key: const Key('add.illustration'),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AtlasSpacing.lg),
            ],
            Text(
              'Kiyimni suratga oling',
              textAlign: TextAlign.center,
              style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              'Kiyimni yorug‘ joyda, tekis fonda bitta o‘zini suratga oling. Lookly turini, rangini va materialini aniqlaydi.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
            ),
            const SizedBox(height: AtlasSpacing.lg),
            _SourceRow(
              key: const Key('add.camera'),
              glyph: LucideGlyph.camera,
              label: 'Kamera',
              onTap: () => onPick(PhotoSource.camera),
            ),
            const SizedBox(height: AtlasCards.gap),
            _SourceRow(
              key: const Key('add.gallery'),
              glyph: LucideGlyph.image,
              label: 'Galereyadan tanlash',
              onTap: () => onPick(PhotoSource.gallery),
            ),
            const SizedBox(height: AtlasSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: LucideIcon(LucideGlyph.shieldCheck, size: 22, color: AtlasColors.textSecondary),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Joylashuv va boshqa yashirin ma’lumotlar rasmdan olib tashlanadi.', style: note),
                      const SizedBox(height: AtlasSpacing.xs),
                      Text(
                        'Rasm tahlil uchun tashqi AI xizmatiga yuborilishi mumkin.',
                        key: const Key('add.aiDisclosure'),
                        style: note,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// Below this height the illustration is left out.
  static const _minIllustration = 100.0;
}

/// "Kamera" / "Galereyadan tanlash": a white card with an icon tile, the
/// label and a chevron; one button for screen readers.
class _SourceRow extends StatelessWidget {
  const _SourceRow({super.key, required this.glyph, required this.label, required this.onTap});
  final LucideGlyph glyph;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: LooklyCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: AtlasCards.padding, vertical: AtlasSpacing.sm),
        child: Row(
          children: [
            _IconTile(glyph),
            const SizedBox(width: AtlasSpacing.md),
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: AtlasSpacing.xs),
            const LucideIcon(LucideGlyph.chevronRight, size: 20, color: AtlasColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// A progress card: the sparkle, the step, the share done (when known) and
/// a violet bar; read aloud as it changes.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({super.key, required this.label, this.value});
  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final percent = value == null ? null : '${(value! * 100).round()}%';
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    return Semantics(
      liveRegion: true,
      label: percent == null ? label : '$label $percent',
      excludeSemantics: true,
      child: LooklyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const LucideIcon(LucideGlyph.sparkles, size: 22, color: AtlasColors.accent),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(child: Text(label, style: style)),
                if (percent != null) ...[
                  const SizedBox(width: AtlasSpacing.xs),
                  Text(
                    percent,
                    style: style?.copyWith(color: AtlasColors.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AtlasSpacing.sm),
            LinearProgressIndicator(
              value: value,
              minHeight: 10,
              borderRadius: BorderRadius.circular(AtlasRadii.pill),
              color: AtlasColors.accent,
              backgroundColor: AtlasColors.accentSoft,
            ),
          ],
        ),
      ),
    );
  }
}

class _Upload extends ConsumerWidget {
  const _Upload({required this.state});
  final AddItemState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(addItemControllerProvider.notifier);
    final job = state.job!;
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) => _Scroll(
        children: [
          // The photo as large as the controls under it allow, never so small
          // that the garment is lost; the page scrolls when both do not fit.
          SizedBox(
            height: (constraints.maxHeight * 0.48).clamp(180.0, 420.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AtlasColors.surface,
                borderRadius: AtlasCards.shape,
                border: Border.all(color: AtlasColors.surface, width: 1.5),
                boxShadow: AtlasShadows.tile,
              ),
              child: ClipRRect(
                borderRadius: AtlasCards.shape,
                child: ColoredBox(
                  color: AtlasColors.cutout,
                  child: Image.memory(
                    job.image.bytes,
                    key: const Key('add.preview'),
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    semanticLabel: state.usesCutout ? 'Tanlangan rasm, foni olib tashlangan' : 'Tanlangan rasm',
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AtlasCards.gap),
          if (state.phase == AddPhase.preview && state.cutout != null) ...[
            // The icon, the title and the switch on one row and the line under
            // them across the card, so no word breaks on a narrow phone.
            MergeSemantics(
              child: LooklyCard(
                onTap: () => c.chooseCutout(!state.usesCutout),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const _IconTile(LucideGlyph.image, size: 40),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(
                          child: Text(
                            'Fonni olib tashlash',
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Switch(
                          key: const Key('add.cutout'),
                          value: state.usesCutout,
                          onChanged: c.chooseCutout,
                          activeTrackColor: AtlasColors.accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: AtlasSpacing.xs),
                    Text(
                      'Telefonning o‘zida bajariladi: rasm faqat yuklaganingizda yuboriladi.',
                      style: text.bodySmall?.copyWith(color: AtlasColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AtlasCards.gap),
          ],
          ...switch (state.phase) {
            AddPhase.uploading || AddPhase.analysing => [
              if (state.phase == AddPhase.uploading)
                _ProgressCard(key: const Key('add.uploading'), label: 'Yuklanmoqda…', value: state.progress)
              else
                const _ProgressCard(key: Key('add.analysing'), label: 'Tahlil qilinmoqda…'),
              const SizedBox(height: AtlasSpacing.xs),
              _TextAction(key: const Key('add.cancel'), label: 'Bekor qilish', onPressed: c.cancel),
            ],
            AddPhase.failed => [
              LooklyCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LucideIcon(LucideGlyph.circleAlert, size: 22, color: AtlasColors.error),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          WardrobeMessages.uploadFailed(state.failure),
                          key: const Key('add.failure'),
                          style: text.bodyMedium?.copyWith(color: AtlasColors.error),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AtlasSpacing.md),
              LooklyPillButton(key: const Key('add.retry'), label: 'Qayta urinish', expand: true, onPressed: c.upload),
              const SizedBox(height: AtlasSpacing.sm),
              LooklyPillButton(
                key: const Key('add.another'),
                label: 'Boshqa rasm tanlash',
                filled: false,
                expand: true,
                onPressed: c.reset,
              ),
            ],
            _ => [
              if (state.recovered)
                Padding(
                  padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
                  child: Text(
                    'Bu rasm avval yuklanayotgan edi — takror qo‘shilmasligi ta’minlanadi.',
                    key: const Key('add.recoveredNote'),
                    style: text.bodySmall?.copyWith(color: AtlasColors.textSecondary),
                  ),
                ),
              LooklyPillButton(key: const Key('add.upload'), label: 'Yuklash', expand: true, onPressed: c.upload),
              const SizedBox(height: AtlasSpacing.sm),
              LooklyPillButton(
                key: const Key('add.another'),
                label: 'Boshqa rasm tanlash',
                filled: false,
                expand: true,
                onPressed: c.reset,
              ),
            ],
          },
        ],
      ),
    );
  }
}

/// A violet text button, 48 pt tall ("Bekor qilish").
class _TextAction extends StatelessWidget {
  const _TextAction({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AtlasColors.accent,
        minimumSize: const Size.fromHeight(kAtlasMinTouchTarget),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.accent),
      ),
    );
  }
}

class _Success extends ConsumerWidget {
  const _Success({required this.state});
  final AddItemState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = state.item!;
    final c = ref.read(addItemControllerProvider.notifier);
    final text = Theme.of(context).textTheme;
    final review = state.phase == AddPhase.needsCorrection;
    void edit() => context.push(AtlasRoutes.wardrobeItemEdit(item.id));
    return _Scroll(
      key: Key(review ? 'add.needsCorrection' : 'add.completed'),
      children: [
        // Added either way; when something is to check, the amber notice
        // above the attributes says so.
        ExcludeSemantics(
          child: Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(color: AtlasColors.success, shape: BoxShape.circle),
              child: const Center(child: LucideIcon(LucideGlyph.check, size: 26, color: AtlasColors.onAccent)),
            ),
          ),
        ),
        const SizedBox(height: AtlasSpacing.md),
        Semantics(
          liveRegion: true,
          child: Text(
            review ? 'Qo‘shildi — tekshirib chiqing' : 'Garderobga qo‘shildi',
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
        ),
        if (state.result!.replayed)
          Padding(
            padding: const EdgeInsets.only(top: AtlasSpacing.xs),
            child: Text(
              'Bu rasm avvalroq yuklangan ekan — takror qo‘shilmadi.',
              key: const Key('add.replayed'),
              style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
        const SizedBox(height: AtlasSpacing.md),
        // The photo that was sent (the one without background when chosen),
        // framed like the preview so it reads as the same picture.
        Center(
          child: Container(
            width: 140,
            height: 140,
            decoration: const BoxDecoration(
              color: AtlasColors.cutout,
              borderRadius: AtlasCards.shape,
              boxShadow: AtlasShadows.tile,
            ),
            child: ClipRRect(
              borderRadius: AtlasCards.shape,
              child: Image.memory(
                state.job!.image.bytes,
                key: const Key('add.sentPhoto'),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
        const SizedBox(height: AtlasSpacing.md),
        AttributeReviewList(item: item, acknowledged: state.acknowledged, onAcknowledge: c.acknowledge, onEdit: edit),
        const SizedBox(height: AtlasSpacing.md),
        LooklyPillButton(
          key: const Key('add.open'),
          label: 'Kiyimni ko‘rish',
          expand: true,
          onPressed: () => context.pushReplacement(AtlasRoutes.wardrobeItem(item.id)),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        LooklyPillButton(
          key: const Key('add.edit'),
          label: 'Xususiyatlarni tuzatish',
          filled: false,
          expand: true,
          onPressed: edit,
        ),
        const SizedBox(height: AtlasSpacing.sm),
        LooklyPillButton(
          key: const Key('add.more'),
          label: 'Yana qo‘shish',
          filled: false,
          expand: true,
          onPressed: c.reset,
        ),
      ],
    );
  }
}

class _Rejected extends StatelessWidget {
  const _Rejected({required this.state, required this.onAgain});
  final AddItemState state;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    return _Scroll(
      children: [
        const SizedBox(height: AtlasSpacing.lg),
        const Center(child: _IconTile(LucideGlyph.imageOff, size: 72)),
        const SizedBox(height: AtlasSpacing.md),
        LooklyCard(
          child: Semantics(
            liveRegion: true,
            child: Text(
              WardrobeMessages.reject(state.reject!, source: state.deniedSource),
              key: const Key('add.rejected'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AtlasColors.textPrimary),
            ),
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        LooklyPillButton(
          key: const Key('add.pickAgain'),
          label: 'Boshqa rasm tanlash',
          expand: true,
          onPressed: onAgain,
        ),
      ],
    );
  }
}
