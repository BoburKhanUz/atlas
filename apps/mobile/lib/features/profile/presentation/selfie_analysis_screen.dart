import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/media/image_preparer.dart' show PreparationError;
import '../../../core/media/photo_picker.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/subscription/premium_offer_button.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/color_profile.dart';
import '../domain/photo_rejection.dart';
import '../providers.dart';
import 'color_profile_screen.dart' show ColorProfileReport, ColorProfileView;
import 'selfie_analysis_controller.dart';

/// Consent → camera (front) or gallery → analysis (the owner's mockup
/// `design/m5-color-profile.png`). No permission is asked before the user
/// has read the consent and chosen a source. While the owner has the colour
/// analysis switched off (P1.4), the notice says so and nothing can be sent.
class SelfieAnalysisScreen extends ConsumerWidget {
  const SelfieAnalysisScreen({super.key});

  static List<String> _consent(AppLocalizations l) => [
    l.selfieConsentOnce,
    l.selfieConsentResult,
    l.selfieConsentDelete,
    l.selfieConsentExif,
    l.selfieConsentEstimate,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(selfieAnalysisControllerProvider);
    final c = ref.read(selfieAnalysisControllerProvider.notifier);
    final on = ref.watch(featureSwitchesProvider.select((f) => f.colorProfile));
    final offer = ref.watch(premiumOfferProvider);
    final text = Theme.of(context).textTheme;
    final busy = s.phase == SelfiePhase.picking || s.phase == SelfiePhase.preparing || s.phase == SelfiePhase.analysing;
    final bottom = AtlasSpacing.md + MediaQuery.paddingOf(context).bottom;
    final padding = EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, bottom);
    final disabled = LooklyNotice(
      key: const Key('selfie.disabled'),
      message: UserMessages.featureDisabled,
      liveRegion: true,
    );
    final errorStyle = text.bodyMedium?.copyWith(color: context.palette.error, fontWeight: FontWeight.w600);
    // Opened directly there is nothing to go back to: land on the colour profile.
    void leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.profileColor);

    final Widget body = switch (s.phase) {
      SelfiePhase.consent || SelfiePhase.picking => ListView(
        key: const Key('selfie.consent'),
        padding: padding,
        children: [
          FittedTitle(
            context.l10n.selfieTitle,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: context.palette.ink,
              fontSize: 26,
              height: 1.15,
            ),
          ),
          const SizedBox(height: AtlasSpacing.md),
          LooklyCard(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.sm, 20, AtlasSpacing.sm),
            child: Column(
              children: [
                for (final line in _consent(context.l10n))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LucideIcon(LucideGlyph.shieldCheck, size: 24, color: context.palette.accent),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(
                          child: Text(line, style: text.bodyMedium?.copyWith(color: context.palette.ink)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AtlasSpacing.sm),
          DecoratedBox(
            decoration: BoxDecoration(color: context.palette.lilac, borderRadius: AtlasRadii.card),
            child: Padding(
              padding: const EdgeInsets.all(AtlasSpacing.md),
              child: Row(
                children: [
                  LucideIcon(LucideGlyph.sun, size: 24, color: context.palette.accent),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${context.l10n.selfieTipLead} ',
                            style: TextStyle(fontWeight: FontWeight.w800, color: context.palette.ink),
                          ),
                          TextSpan(text: context.l10n.selfieTip),
                        ],
                      ),
                      style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (s.pickFailed) ...[
            const SizedBox(height: AtlasSpacing.sm),
            Semantics(
              liveRegion: true, // announced: the camera or gallery closed with nothing
              child: Text(context.l10n.selfiePickFailed, key: const Key('selfie.pickFailed'), style: errorStyle),
            ),
          ],
          if (s.denied != null) ...[
            const SizedBox(height: AtlasSpacing.sm),
            Text(
              s.denied == PhotoSource.camera ? context.l10n.selfieCameraDenied : context.l10n.selfiePhotosDenied,
              key: const Key('selfie.denied'),
              style: errorStyle,
            ),
          ],
          const SizedBox(height: AtlasSpacing.lg),
          if (!on) ...[disabled, const SizedBox(height: AtlasSpacing.sm)],
          LooklyPillButton(
            key: const Key('selfie.camera'),
            label: context.l10n.selfieAgreeCamera,
            glyph: LucideGlyph.camera,
            expand: true,
            loading: s.phase == SelfiePhase.picking,
            onPressed: on ? () => c.pick(PhotoSource.camera) : null,
          ),
          const SizedBox(height: AtlasSpacing.sm),
          LooklyPillButton(
            key: const Key('selfie.gallery'),
            label: context.l10n.selfieAgreeGallery,
            glyph: LucideGlyph.image,
            filled: false,
            expand: true,
            onPressed: s.phase == SelfiePhase.picking || !on ? null : () => c.pick(PhotoSource.gallery),
          ),
        ],
      ),
      SelfiePhase.preparing || SelfiePhase.analysing => Center(
        key: const Key('selfie.progress'),
        child: Padding(
          padding: const EdgeInsets.all(AtlasSpacing.screen),
          child: LooklyCard(
            padding: const EdgeInsets.all(AtlasSpacing.lg),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 40,
                    child: CircularProgressIndicator(strokeWidth: 3, color: context.palette.accent),
                  ),
                  const SizedBox(height: AtlasSpacing.md),
                  Text(
                    s.phase == SelfiePhase.preparing ? context.l10n.selfiePreparing : context.l10n.selfieAnalysing,
                    textAlign: TextAlign.center,
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      SelfiePhase.done => ListView(
        key: const Key('selfie.done'),
        padding: padding,
        children: [
          ColorProfileView(
            analysed: s.result!,
            footer: ColorProfileReport(profile: s.result!.profile, keyPrefix: 'selfie.result'),
          ),
          const SizedBox(height: AtlasSpacing.md),
          LooklyPillButton(
            key: const Key('selfie.finish'),
            label: context.l10n.commonDone,
            glyph: LucideGlyph.check,
            expand: true,
            onPressed: leave,
          ),
        ],
      ),
      SelfiePhase.rejected => _Message(
        key: const Key('selfie.rejected'),
        padding: padding,
        text: switch (s.rejection) {
          PreparationError.tooSmall => context.l10n.selfieTooSmall,
          PreparationError.tooLarge => context.l10n.selfieTooLarge,
          _ => serverRejection(s.failure),
        },
        actions: [
          LooklyPillButton(
            key: const Key('selfie.again'),
            label: context.l10n.selfieOtherPhoto,
            glyph: LucideGlyph.camera,
            expand: true,
            onPressed: c.restart,
          ),
        ],
      ),
      SelfiePhase.failed => _Message(
        key: const Key('selfie.failed'),
        padding: padding,
        text: s.failure?.userMessage ?? context.l10n.selfieNotAnalysed,
        actions: [
          // Premium-only (B11): neither a retry nor another photo can help;
          // the paywall while payments are on.
          if (s.failure?.needsPremium ?? false) ...[
            if (offer) const PremiumOfferButton(),
            LooklyPillButton(
              key: const Key('selfie.close'),
              label: context.l10n.commonClose,
              glyph: LucideGlyph.x,
              filled: !offer,
              expand: true,
              onPressed: leave,
            ),
          ] else ...[
            if (!on) disabled,
            LooklyPillButton(
              key: const Key('selfie.retry'),
              label: context.l10n.commonRetry,
              glyph: LucideGlyph.refresh,
              expand: true,
              onPressed: on ? c.analyse : null,
            ),
            LooklyPillButton(
              key: const Key('selfie.other'),
              label: context.l10n.selfieOtherPhoto,
              glyph: LucideGlyph.camera,
              filled: false,
              expand: true,
              onPressed: c.restart,
            ),
          ],
        ],
      ),
      SelfiePhase.unknown => ListView(
        key: const Key('selfie.unknown'),
        padding: padding,
        children: [
          LooklyNotice(liveRegion: true, message: context.l10n.selfieUnknown),
          const SizedBox(height: AtlasSpacing.md),
          switch (s.serverCurrent) {
            final Analysed a => ColorProfileView(
              analysed: a,
              footer: ColorProfileReport(profile: a.profile, keyPrefix: 'selfie.result'),
            ),
            NotAnalysed() => _Plain(key: const Key('selfie.unknown.none'), text: context.l10n.selfieUnknownNone),
            null => _Plain(key: const Key('selfie.unknown.unread'), text: context.l10n.selfieUnknownUnread),
          },
          const SizedBox(height: AtlasSpacing.md),
          if (s.hasImage) ...[
            if (!on) ...[disabled, const SizedBox(height: AtlasSpacing.sm)],
            LooklyPillButton(
              key: const Key('selfie.analyseAgain'),
              label: context.l10n.selfieAnalyseAgain,
              glyph: LucideGlyph.refresh,
              expand: true,
              onPressed: on ? c.analyse : null,
            ),
            const SizedBox(height: AtlasSpacing.sm),
          ],
          LooklyPillButton(
            key: const Key('selfie.close'),
            label: context.l10n.commonClose,
            glyph: LucideGlyph.x,
            filled: false,
            expand: true,
            onPressed: leave,
          ),
        ],
      ),
    };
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
                  title: context.l10n.selfieScreenTitle,
                  backKey: const Key('selfie.back'),
                  onBack: busy ? null : leave,
                ),
                Expanded(child: FadedEdges(child: body)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A refused photo or a failed analysis: what happened, then the ways on.
class _Message extends StatelessWidget {
  const _Message({super.key, required this.text, required this.actions, required this.padding});
  final String text;
  final List<Widget> actions;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => ListView(
    padding: padding,
    children: [
      LooklyCard(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LucideIcon(LucideGlyph.circleAlert, size: 24, color: context.palette.error),
            const SizedBox(width: AtlasSpacing.sm),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.palette.ink)),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AtlasSpacing.lg),
      for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: AtlasSpacing.sm), a],
    ],
  );
}

/// A short line on a white card (the unknown outcome without a profile).
class _Plain extends StatelessWidget {
  const _Plain({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => LooklyCard(
    padding: const EdgeInsets.all(20),
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.palette.ink)),
  );
}

/// The server's reason for refusing the photo, as advice for the next one
/// (which reason it is: [photoRejectionOf]).
@visibleForTesting
String serverRejection(ApiFailure? f) => switch (photoRejectionOf(f)) {
  PhotoRejection.tooDark => AppStrings.current.selfieRejectDark,
  PhotoRejection.overexposed => AppStrings.current.selfieRejectBright,
  PhotoRejection.blurry => AppStrings.current.selfieRejectBlurry,
  PhotoRejection.background => AppStrings.current.selfieRejectBackground,
  PhotoRejection.lowQuality => AppStrings.current.selfieRejectQuality,
  PhotoRejection.skinNotVisible => AppStrings.current.selfieRejectSkin,
  PhotoRejection.tooSmall => AppStrings.current.selfieTooSmall,
  PhotoRejection.other => AppStrings.current.selfieRejectOther,
};
