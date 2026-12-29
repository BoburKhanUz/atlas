import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/profile/options.dart';
import '../../../core/profile/profile_data.dart' show ProfileLimits;
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_choice_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../onboarding_gate.dart';
import '../providers.dart';
import 'onboarding_controller.dart';

/// Welcome → style → profile → colours → finish. Every step after the
/// welcome is optional; "Skip all" leaves at any time. Nothing is sent
/// until Finish.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);
    final saving = draft.save == SaveStatus.saving;
    final step = draft.step;
    final total = OnboardingStep.values.length;

    return PopScope(
      canPop: step == OnboardingStep.welcome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.back();
      },
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  step: step,
                  total: total,
                  onBack: saving ? null : controller.back,
                  onSkipAll: saving || step == OnboardingStep.finish ? null : controller.skipAll,
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: AtlasMotion.of(context, AtlasMotion.normal),
                    child: KeyedSubtree(
                      key: ValueKey(step),
                      child: _StepBody(step: step, draft: draft, enabled: !saving),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AtlasSpacing.screen,
                    AtlasSpacing.xs,
                    AtlasSpacing.screen,
                    AtlasSpacing.md,
                  ),
                  child: _Actions(step: step, saving: saving),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The mockup's top row: the round back button (none on the welcome, where
/// there is nothing to go back to), "Qadam N / 5" over a thin progress bar,
/// and "O‘tkazib yuborish" on the right.
class _Header extends StatelessWidget {
  const _Header({required this.step, required this.total, required this.onBack, required this.onSkipAll});

  final OnboardingStep step;
  final int total;

  /// Null: shown disabled.
  final VoidCallback? onBack;

  /// Null: shown disabled.
  final VoidCallback? onSkipAll;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final n = step.index + 1;
    return Padding(
      // The circle lines up with the content (a 44 pt circle in a 48 pt target).
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.xxs, AtlasSpacing.screen - 6, 0),
      child: Row(
        children: [
          if (step != OnboardingStep.welcome)
            RoundIconButton(
              key: const Key('onboarding.back'),
              glyph: LucideGlyph.chevronLeft,
              label: context.l10n.commonBack,
              onPressed: onBack,
            )
          else
            const SizedBox(width: kAtlasMinTouchTarget),
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            flex: 2,
            child: Semantics(
              key: const Key('onboarding.progress'),
              label: context.l10n.onboardingStepOf(n, total),
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${context.l10n.onboardingStep} ',
                          style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.ink),
                        ),
                        TextSpan(text: '$n / $total'),
                      ],
                    ),
                    style: text.labelLarge?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: AtlasSpacing.xxs + 2),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AtlasRadii.pill),
                      child: LinearProgressIndicator(
                        value: n / total,
                        minHeight: 6,
                        color: context.palette.accentVivid,
                        backgroundColor: context.palette.surface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AtlasSpacing.xs),
          // More of a narrow row than the step's line, so each of its words
          // fits whole when it takes two lines.
          Flexible(
            flex: 3,
            child: TextButton(
              key: const Key('onboarding.skipAll'),
              onPressed: onSkipAll,
              style: TextButton.styleFrom(
                foregroundColor: context.palette.accent,
                disabledForegroundColor: context.palette.textDisabled,
                minimumSize: const Size(kAtlasMinTouchTarget, kAtlasMinTouchTarget),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              // Two lines rather than shortened on a narrow phone with large text.
              child: Text(
                context.l10n.onboardingSkipAll,
                textAlign: TextAlign.end,
                // No colour here: the button's (violet, grey when disabled) applies.
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepBody extends ConsumerWidget {
  const _StepBody({required this.step, required this.draft, required this.enabled});
  final OnboardingStep step;
  final OnboardingDraft draft;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(onboardingControllerProvider.notifier);
    final a = draft.answers;

    return switch (step) {
      OnboardingStep.welcome => _Centred(
        logo: true,
        illustration: 'assets/illustrations/intro_outfit.webp',
        title: context.l10n.onboardingWelcomeTitle,
        subtitle: context.l10n.onboardingWelcomeBody,
      ),
      OnboardingStep.style => _Questions(
        title: context.l10n.onboardingStyleTitle,
        subtitle: context.l10n.onboardingStyleBody,
        cards: [
          ChoiceCard(
            key: const Key('onboarding.section.style.like'),
            glyph: LucideGlyph.thumbsUp,
            title: context.l10n.profileLikes,
            child: OptionChips<StyleOption>(
              keyPrefix: 'style.like',
              options: StyleOption.values,
              label: (o) => o.label,
              isSelected: a.preferredStyles.contains,
              enabled: enabled,
              onToggle: (o) => c.update((x) => x.togglePreferredStyle(o)),
            ),
          ),
          ChoiceCard(
            key: const Key('onboarding.section.style.dislike'),
            glyph: LucideGlyph.thumbsDown,
            title: context.l10n.profileDislikes,
            child: OptionChips<StyleOption>(
              keyPrefix: 'style.dislike',
              options: StyleOption.values,
              label: (o) => o.label,
              isSelected: a.dislikedStyles.contains,
              enabled: enabled,
              onToggle: (o) => c.update((x) => x.toggleDislikedStyle(o)),
            ),
          ),
        ],
      ),
      OnboardingStep.profile => _Questions(
        title: context.l10n.onboardingForYouTitle,
        subtitle: context.l10n.onboardingForYouBody,
        cards: [
          ChoiceCard(
            key: const Key('onboarding.section.profile.gender'),
            glyph: LucideGlyph.userRound,
            title: context.l10n.onboardingDirection,
            child: OptionChips<GenderOption>(
              keyPrefix: 'profile.gender',
              options: GenderOption.values,
              label: (o) => o.label,
              isSelected: (o) => a.gender == o,
              enabled: enabled,
              onToggle: (o) => c.update((x) => x.withGender(o)),
            ),
          ),
          ChoiceCard(
            key: const Key('onboarding.section.profile.fit'),
            glyph: LucideGlyph.shirt,
            title: context.l10n.onboardingFit,
            child: OptionChips<FitOption>(
              keyPrefix: 'profile.fit',
              options: FitOption.values,
              label: (o) => o.label,
              isSelected: (o) => a.fit == o,
              enabled: enabled,
              onToggle: (o) => c.update((x) => x.withFit(o)),
            ),
          ),
        ],
      ),
      OnboardingStep.colors => _Questions(
        title: context.l10n.profileColors,
        subtitle: context.l10n.onboardingColorsBody(ProfileLimits.listMax),
        cards: [
          ChoiceCard(
            key: const Key('onboarding.section.color.like'),
            glyph: LucideGlyph.thumbsUp,
            title: context.l10n.profileLikes,
            child: OptionChips<ColorOption>(
              keyPrefix: 'color.like',
              options: ColorOption.values,
              maxSelected: ProfileLimits.listMax,
              label: (o) => o.label,
              swatch: (o) => o.swatch,
              isSelected: a.favoriteColors.contains,
              enabled: enabled,
              onToggle: (o) => c.update((x) => x.toggleFavoriteColor(o)),
            ),
          ),
          ChoiceCard(
            key: const Key('onboarding.section.color.dislike'),
            glyph: LucideGlyph.thumbsDown,
            title: context.l10n.profileDislikes,
            note: ref.watch(featureSwitchesProvider.select((f) => f.colorProfile))
                ? context.l10n.onboardingColorsNote
                : null,
            child: OptionChips<ColorOption>(
              keyPrefix: 'color.dislike',
              options: ColorOption.values,
              maxSelected: ProfileLimits.listMax,
              label: (o) => o.label,
              swatch: (o) => o.swatch,
              isSelected: a.dislikedColors.contains,
              enabled: enabled,
              onToggle: (o) => c.update((x) => x.toggleDislikedColor(o)),
            ),
          ),
        ],
      ),
      OnboardingStep.finish => _Centred(
        title: context.l10n.onboardingDoneTitle,
        subtitle: a.isEmpty ? context.l10n.onboardingDoneSkipped : context.l10n.onboardingDoneSaved,
      ),
    };
  }
}

/// The step's title and text, centred (the mockup's "Uslubingiz").
class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // The mockup's large title; smaller on a short phone, where it would
    // otherwise leave little room for the choices.
    final short = MediaQuery.sizeOf(context).height < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A long word shrinks the type rather than breaking on a small phone.
        FittedTitle(
          title,
          textAlign: TextAlign.center,
          style: text.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: context.palette.ink,
            fontSize: short ? 26 : 32,
          ),
        ),
        const SizedBox(height: AtlasSpacing.xs),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
        ),
      ],
    );
  }
}

/// A question step: the heading, then its cards; scrolled content fades out
/// under the header and into the buttons instead of being cut hard.
class _Questions extends StatelessWidget {
  const _Questions({required this.title, required this.subtitle, required this.cards});
  final String title;
  final String subtitle;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return FadedEdges(
      child: SingleChildScrollView(
        // The top and bottom padding are the fade's height, so nothing is
        // faded before a scroll.
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Heading(title: title, subtitle: subtitle),
            for (final (i, card) in cards.indexed) ...[
              SizedBox(height: i == 0 ? AtlasSpacing.lg : AtlasCards.gap),
              card,
            ],
          ],
        ),
      ),
    );
  }
}

/// The welcome and the last step: the logo and the picture (welcome), and
/// the heading, centred in the room between the header and the buttons. The
/// picture shows only where it can be at least [_minIllustration] tall.
class _Centred extends StatelessWidget {
  const _Centred({required this.title, required this.subtitle, this.illustration, this.logo = false});

  final bool logo;
  final String? illustration;
  final String title;
  final String subtitle;

  static const _minIllustration = 100.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 2 * AtlasSpacing.screen;
        // A third of the room at text 1.0, less as the text grows.
        final height = math.min(box.maxHeight * 0.38 / scale, width / Illustration.aspectRatio);
        return FadedEdges(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.md),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 2 * AtlasSpacing.md)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (logo) ...[
                    const Center(child: AtlasLogo(key: Key('onboarding.logo'), size: 44)),
                    const SizedBox(height: AtlasSpacing.lg),
                  ],
                  if (illustration != null && height >= _minIllustration) ...[
                    Center(
                      child: Container(
                        key: const Key('onboarding.illustration'),
                        height: height,
                        width: height * Illustration.aspectRatio,
                        decoration: BoxDecoration(
                          color: context.palette.surface,
                          borderRadius: AtlasCards.shape,
                          boxShadow: context.shadows.tile,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Illustration(asset: illustration!),
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.lg),
                  ],
                  _Heading(title: title, subtitle: subtitle),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The main button (violet) and, where there is one, the second (white).
class _Actions extends ConsumerWidget {
  const _Actions({required this.step, required this.saving});
  final OnboardingStep step;
  final bool saving;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(onboardingControllerProvider.notifier);
    final failure = ref.watch(
      onboardingControllerProvider.select((d) => d.save == SaveStatus.failed ? d.failure?.userMessage : null),
    );
    // As before: "Qayta urinish" for as long as the last save failed, even
    // after an answer changed (which clears the reason).
    final failed = ref.watch(onboardingControllerProvider.select((d) => d.save == SaveStatus.failed));
    final optional = step == OnboardingStep.style || step == OnboardingStep.profile || step == OnboardingStep.colors;
    Widget column(Widget main, Widget? second) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Why the save failed, beside "Qayta urinish": always in view.
        if (failure != null) ...[_Failure(message: failure), const SizedBox(height: AtlasSpacing.sm)],
        main,
        if (second != null) ...[const SizedBox(height: AtlasSpacing.sm), second],
      ],
    );
    if (step == OnboardingStep.finish) {
      // Taken now: the screen is gone once onboarding ends.
      final router = GoRouter.of(context);
      return column(
        LooklyPillButton(
          key: const Key('onboarding.finish'),
          label: failed ? context.l10n.commonRetry : context.l10n.onboardingStart,
          loading: saving,
          expand: true,
          onPressed: c.finish,
        ),
        LooklyPillButton(
          key: const Key('onboarding.finishToWardrobe'),
          label: context.l10n.onboardingFirstItem,
          filled: false,
          expand: true,
          onPressed: saving
              ? null
              : () async {
                  await c.finish();
                  if (ref.read(onboardingGateProvider).status == OnboardingStatus.notRequired) {
                    router.go(AtlasRoutes.wardrobe);
                  }
                },
        ),
      );
    }
    return column(
      LooklyPillButton(
        key: const Key('onboarding.next'),
        label: step == OnboardingStep.welcome ? context.l10n.onboardingBegin : context.l10n.commonContinue,
        expand: true,
        onPressed: c.next,
      ),
      optional
          ? LooklyPillButton(
              key: const Key('onboarding.skipStep'),
              label: context.l10n.onboardingSkipStep,
              filled: false,
              expand: true,
              onPressed: c.skipStep,
            )
          : null,
    );
  }
}

/// Why the answers were not saved (a live region, read out when it appears).
class _Failure extends StatelessWidget {
  const _Failure({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('onboarding.error'),
        padding: const EdgeInsets.all(AtlasSpacing.sm),
        decoration: BoxDecoration(
          color: context.palette.errorSoft,
          borderRadius: const BorderRadius.all(Radius.circular(AtlasCards.inner)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LucideIcon(LucideGlyph.circleAlert, size: 20, color: context.palette.error),
            const SizedBox(width: AtlasSpacing.xs),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
