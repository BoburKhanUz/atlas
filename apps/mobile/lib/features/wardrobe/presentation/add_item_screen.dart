import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_sheet.dart';
import '../../../core/legal/providers.dart';
import '../../../core/media/garment_rejection.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/subscription/premium_offer_button.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../providers.dart';
import 'add_item_controller.dart';
import 'batch_add_controller.dart';
import 'wardrobe_messages.dart';

/// Add a garment (the owner's mockup `design/m5-add-item.png`): camera or
/// gallery → prepared on the device → preview → upload (progress) → back to
/// the wardrobe as soon as the server accepted the photo (the wardrobe shows
/// it while it is analysed, docs/plan/B12.md), or a clear failure with Retry
/// (same upload) or "choose another photo".
class AddItemScreen extends ConsumerWidget {
  const AddItemScreen({super.key, this.returns = false});

  /// Opened from a page that waits for the clothes: it goes back there with
  /// true, not to the wardrobe, once a photo is accepted, also when the rest
  /// of a batch was not.
  final bool returns;

  void _done(BuildContext context, {bool added = true}) =>
      returns && context.canPop() ? context.pop(added) : context.go(AtlasRoutes.wardrobe);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(addItemControllerProvider);
    final c = ref.read(addItemControllerProvider.notifier);
    final batch = ref.watch(batchAddProvider);
    final b = ref.read(batchAddProvider.notifier);
    ref.watch(aiConsentsProvider); // known by the time a source is tapped
    // Accepted: the wardrobe shows the photo while it is analysed.
    ref.listen(addItemControllerProvider.select((s) => s.phase), (_, phase) {
      if (phase == AddPhase.sent) _done(context);
    });
    // Every photo of a batch accepted: nothing to explain.
    ref.listen(batchAddProvider.select((s) => s.allAdded), (_, all) {
      if (!all) return;
      b.closed();
      c.closed();
      _done(context);
    });
    // A batch is over with some photos added: back says so to the page that
    // waits for them.
    final partly = returns && batch.active && !batch.busy && batch.added > 0;
    return PopScope(
      // Back while preparing just leaves (nothing was sent). Back while
      // uploading or saving cancels first; the server may already have
      // accepted the photo, so the wardrobe reloads when this screen closes.
      // A batch is cancelled the same way (after the photo being sent).
      canPop: (!s.busy || s.phase == AddPhase.preparing) && !batch.busy && !partly,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          b.closed();
          return c.closed();
        }
        if (batch.busy) {
          // The summary says what was added; back again leaves.
          b.cancel();
          return;
        }
        if (partly) return _done(context); // closes both flows as it pops
        if (!s.busy) return;
        c.cancel();
        // Leave once the cancel has settled the state; never retried per
        // frame (a second back press tries again).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted && !ref.read(addItemControllerProvider).busy) Navigator.of(context).maybePop();
        });
      },
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: SafeArea(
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
                    _ when batch.active => _Batch(
                      state: batch,
                      onDone: () => _done(context, added: batch.added > 0),
                    ),
                    // The photo goes to the AI service: the consents come
                    // before the photo is taken.
                    AddPhase.choose => _Choose(onPick: (source) => _whenConsented(context, ref, () => c.pick(source))),
                    AddPhase.preparing => Center(
                      child: _Padded(
                        child: _ProgressCard(key: const Key('add.preparing'), label: context.l10n.selfiePreparing),
                      ),
                    ),
                    AddPhase.preview ||
                    AddPhase.uploading ||
                    AddPhase.saving ||
                    AddPhase.sent ||
                    AddPhase.failed => _Upload(state: s),
                    AddPhase.rejected => _Rejected(state: s, onAgain: c.reset),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Runs [action], which sends a photo to the AI service, once the consents
/// allow it (asked for here when one is missing).
Future<void> _whenConsented(BuildContext context, WidgetRef ref, FutureOr<void> Function() action) async {
  if (await ensureAiConsents(context, ref) && context.mounted) await action();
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
            label: context.l10n.commonBack,
            // Through the route, so a running upload is cancelled first. Opened on
            // its own (nothing below it), it cancels and goes to the wardrobe.
            onPressed: () {
              if (context.canPop()) {
                Navigator.of(context).maybePop();
                return;
              }
              final container = ProviderScope.containerOf(context);
              final c = container.read(addItemControllerProvider.notifier);
              c.cancel();
              c.closed();
              final b = container.read(batchAddProvider.notifier);
              if (container.read(batchAddProvider).busy) {
                b.cancel();
                return; // the summary says what was added; back again leaves
              }
              b.closed();
              context.go(AtlasRoutes.wardrobe);
            },
          ),
          Expanded(
            // Two lines rather than shortened on a narrow phone with large text.
            child: FittedTitle(
              context.l10n.wardrobeAddItem,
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
  const _Scroll({required this.children});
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
      decoration: BoxDecoration(color: context.palette.accentSoft, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Center(
        child: LucideIcon(glyph, size: size / 2, color: context.palette.accent),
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
    final note = text.bodySmall?.copyWith(color: context.palette.textSecondary);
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
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: AtlasCards.shape,
                    border: Border.all(color: context.palette.hairline),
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
              context.l10n.addPhotoTitle,
              textAlign: TextAlign.center,
              style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              context.l10n.addPhotoBody,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
            ),
            const SizedBox(height: AtlasSpacing.lg),
            _SourceRow(
              key: const Key('add.camera'),
              glyph: LucideGlyph.camera,
              label: context.l10n.addCamera,
              onTap: () => onPick(PhotoSource.camera),
            ),
            const SizedBox(height: AtlasCards.gap),
            _SourceRow(
              key: const Key('add.gallery'),
              glyph: LucideGlyph.image,
              label: context.l10n.addGallery,
              onTap: () => onPick(PhotoSource.gallery),
            ),
            const SizedBox(height: AtlasSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: LucideIcon(LucideGlyph.shieldCheck, size: 22, color: context.palette.textSecondary),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.l10n.addPrivacyExif, style: note),
                      const SizedBox(height: AtlasSpacing.xs),
                      Text(context.l10n.addPrivacyAi, key: const Key('add.aiDisclosure'), style: note),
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
            LucideIcon(LucideGlyph.chevronRight, size: 20, color: context.palette.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// A progress card: the sparkle, the step, the share done (when known) and
/// a violet bar; read aloud as it changes.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({super.key, required this.label, this.value, this.showPercent = true});
  final String label;
  final double? value;

  /// False when [label] already counts the steps ("Rasm 2 / 5").
  final bool showPercent;

  @override
  Widget build(BuildContext context) {
    final percent = value == null || !showPercent ? null : '${(value! * 100).round()}%';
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
                LucideIcon(LucideGlyph.sparkles, size: 22, color: context.palette.accent),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(child: Text(label, style: style)),
                if (percent != null) ...[
                  const SizedBox(width: AtlasSpacing.xs),
                  Text(
                    percent,
                    style: style?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AtlasSpacing.sm),
            LinearProgressIndicator(
              value: value,
              minHeight: 10,
              borderRadius: BorderRadius.circular(AtlasRadii.pill),
              color: context.palette.accent,
              backgroundColor: context.palette.accentSoft,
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
                color: context.palette.surface,
                borderRadius: AtlasCards.shape,
                border: Border.all(color: context.palette.hairline),
              ),
              child: ClipRRect(
                borderRadius: AtlasCards.shape,
                child: ColoredBox(
                  color: context.palette.cutout,
                  child: Image.memory(
                    job.image.bytes,
                    key: const Key('add.preview'),
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    semanticLabel: state.usesCutout ? context.l10n.addChosenCutout : context.l10n.addChosen,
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
                            context.l10n.addRemoveBackground,
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Switch(
                          key: const Key('add.cutout'),
                          value: state.usesCutout,
                          onChanged: c.chooseCutout,
                          activeTrackColor: context.palette.accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: AtlasSpacing.xs),
                    Text(
                      context.l10n.addOnDevice,
                      style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AtlasCards.gap),
          ],
          ...switch (state.phase) {
            AddPhase.uploading || AddPhase.saving => [
              if (state.phase == AddPhase.uploading)
                _ProgressCard(key: const Key('add.uploading'), label: context.l10n.addUploading, value: state.progress)
              else
                _ProgressCard(key: const Key('add.saving'), label: context.l10n.addSaving),
              const SizedBox(height: AtlasSpacing.xs),
              _TextAction(key: const Key('add.cancel'), label: context.l10n.commonCancel, onPressed: c.cancel),
            ],
            // Accepted: the screen is leaving for the wardrobe.
            AddPhase.sent => [_ProgressCard(key: const Key('add.sent'), label: context.l10n.addSaving, value: 1)],
            AddPhase.failed => [
              LooklyCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LucideIcon(LucideGlyph.circleAlert, size: 22, color: context.palette.error),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          WardrobeMessages.uploadFailed(state.failure),
                          key: const Key('add.failure'),
                          style: text.bodyMedium?.copyWith(color: context.palette.error),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AtlasSpacing.md),
              LooklyPillButton(
                key: const Key('add.retry'),
                label: context.l10n.commonRetry,
                expand: true,
                onPressed: () => _whenConsented(context, ref, c.upload),
              ),
              const SizedBox(height: AtlasSpacing.sm),
              LooklyPillButton(
                key: const Key('add.another'),
                label: context.l10n.addOtherPhoto,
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
                    context.l10n.addResumed,
                    key: const Key('add.recoveredNote'),
                    style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                  ),
                ),
              LooklyPillButton(
                key: const Key('add.upload'),
                label: context.l10n.addUpload,
                expand: true,
                onPressed: () => _whenConsented(context, ref, c.upload),
              ),
              const SizedBox(height: AtlasSpacing.sm),
              LooklyPillButton(
                key: const Key('add.another'),
                label: context.l10n.addOtherPhoto,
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

/// Several gallery photos (docs/plan/R1.md): the progress while they are
/// sent, then what was added and why the others were not.
class _Batch extends ConsumerWidget {
  const _Batch({required this.state, required this.onDone});

  /// Leaves once the summary was read.
  final VoidCallback onDone;
  final BatchAddState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.read(batchAddProvider.notifier);
    final text = Theme.of(context).textTheme;
    final total = state.items.length;
    final title = text.headlineSmall?.copyWith(fontWeight: FontWeight.w800);
    if (state.busy) {
      final current = state.current;
      return _Scroll(
        children: [
          Text(WardrobeMessages.batchTitle(total), textAlign: TextAlign.center, style: title),
          const SizedBox(height: AtlasSpacing.lg),
          // The photo being sent, small: which one "3 / 7" is.
          if (current != null) ...[
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.palette.surface,
                  borderRadius: AtlasCards.shape,
                  border: Border.all(color: context.palette.hairline),
                ),
                child: ClipRRect(
                  borderRadius: AtlasCards.shape,
                  child: ColoredBox(
                    color: context.palette.cutout,
                    child: Image.memory(
                      current,
                      key: const Key('batch.current'),
                      height: _batchPhoto,
                      width: _batchPhoto,
                      cacheHeight: (_batchPhoto * MediaQuery.devicePixelRatioOf(context)).round(),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AtlasCards.gap),
          ],
          _ProgressCard(
            key: const Key('batch.progress'),
            label: state.stopping
                ? WardrobeMessages.batchStopping
                : state.phase == BatchPhase.waiting
                ? WardrobeMessages.batchWaiting
                : WardrobeMessages.batchSending(state.position, total),
            value: total == 0 ? null : state.handled / total,
            showPercent: false,
          ),
          if (!state.stopping) ...[
            const SizedBox(height: AtlasSpacing.xs),
            _TextAction(key: const Key('batch.cancel'), label: context.l10n.commonCancel, onPressed: b.cancel),
          ],
        ],
      );
    }
    final problems = [
      for (final (i, item) in state.items.indexed)
        if (item.status != BatchItemStatus.added) (i, item),
    ];
    return _Scroll(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            WardrobeMessages.batchSummary(state.added, total),
            key: const Key('batch.summary'),
            textAlign: TextAlign.center,
            style: title,
          ),
        ),
        if (state.added > 0) ...[
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            WardrobeMessages.batchAddedNote,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
        ],
        const SizedBox(height: AtlasSpacing.lg),
        if (problems.isNotEmpty || state.dropped > 0)
          LooklyCard(
            key: const Key('batch.problems'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (n, (i, item)) in problems.indexed) ...[
                  if (n > 0) const SizedBox(height: AtlasSpacing.md),
                  _Problem(label: WardrobeMessages.batchPhoto(i), message: WardrobeMessages.batchItem(item)),
                ],
                if (state.dropped > 0) ...[
                  if (problems.isNotEmpty) const SizedBox(height: AtlasSpacing.md),
                  _Problem(message: WardrobeMessages.batchDropped(state.dropped)),
                ],
              ],
            ),
          ),
        // The free wardrobe filled up on the way (B11): the paywall while
        // payments are on.
        if (problems.any((p) => p.$2.reject == RejectReason.wardrobeFull))
          const PremiumOfferButton(key: Key('batch.premium'), topGap: AtlasSpacing.lg),
        const SizedBox(height: AtlasSpacing.lg),
        if (state.canRetry) ...[
          LooklyPillButton(
            key: const Key('batch.retry'),
            label: context.l10n.commonRetry,
            expand: true,
            onPressed: () => _whenConsented(context, ref, b.retry),
          ),
          const SizedBox(height: AtlasSpacing.sm),
        ],
        LooklyPillButton(
          key: const Key('batch.toWardrobe'),
          label: context.l10n.addBackToWardrobe,
          filled: !state.canRetry,
          expand: true,
          onPressed: () {
            b.closed();
            ref.read(addItemControllerProvider.notifier).closed();
            onDone();
          },
        ),
      ],
    );
  }

  /// The side of the photo being sent.
  static const _batchPhoto = 144.0;
}

/// One photo of the batch that is not in the wardrobe, and why.
class _Problem extends StatelessWidget {
  const _Problem({this.label, required this.message});
  final String? label;
  final String message;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: LucideIcon(LucideGlyph.circleAlert, size: 20, color: context.palette.textSecondary),
          ),
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label case final label?) Text(label, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(message, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
              ],
            ),
          ),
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
        foregroundColor: context.palette.accent,
        minimumSize: const Size.fromHeight(kAtlasMinTouchTarget),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700, color: context.palette.accent),
      ),
    );
  }
}

class _Rejected extends StatelessWidget {
  const _Rejected({required this.state, required this.onAgain});
  final AddItemState state;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final reject = state.reject!;
    final full = reject == RejectReason.wardrobeFull;
    return _Scroll(
      children: [
        const SizedBox(height: AtlasSpacing.lg),
        Center(child: _IconTile(full ? LucideGlyph.gem : LucideGlyph.imageOff, size: 72)),
        const SizedBox(height: AtlasSpacing.md),
        LooklyCard(
          child: Semantics(
            liveRegion: true,
            child: Text(
              garmentRejection(reject, source: state.deniedSource, failure: state.failure),
              key: const Key('add.rejected'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textPrimary),
            ),
          ),
        ),
        // The free wardrobe is full (B11): another photo cannot help; the
        // paywall while payments are on, else the back button leaves.
        if (full)
          const PremiumOfferButton(topGap: AtlasSpacing.lg)
        else ...[
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            key: const Key('add.pickAgain'),
            label: context.l10n.addOtherPhoto,
            expand: true,
            onPressed: onAgain,
          ),
        ],
      ],
    );
  }
}
