import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/language/app_language.dart';
import '../../../core/language/providers.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/sparkle_cluster.dart';
import 'language_option.dart';

/// The app's language in the profile (`design/m3-language-profile.jpg`): the
/// three languages with their codes, "Telefoningiz tili" under the phone's
/// own one, and "Til darhol o‘zgaradi." A tap changes the whole app at once,
/// keeps the choice on the phone and saves it in the profile.
class LanguageSettingsScreen extends ConsumerWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appLanguageControllerProvider);
    final chosen = ref.watch(appLanguageProvider);
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          child: Column(
            children: [
              LooklyTopBar(
                title: l.languageSettingsTitle,
                backKey: const Key('languageSettings.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AtlasSpacing.screen,
                    AtlasSpacing.md,
                    AtlasSpacing.screen,
                    AtlasSpacing.xl,
                  ),
                  children: [
                    const _Emblem(),
                    const SizedBox(height: AtlasSpacing.lg),
                    for (final language in AppLanguage.values) ...[
                      LanguageOption(
                        key: Key('languageSettings.${language.name}'),
                        language: language,
                        selected: language == chosen,
                        badge: LanguageBadge.code,
                        line: language == controller.phoneLanguage ? l.languagePhoneLanguage : null,
                        onTap: () => unawaited(controller.change(language)),
                      ),
                      const SizedBox(height: AtlasSpacing.sm),
                    ],
                    const SizedBox(height: AtlasSpacing.md),
                    Text(
                      l.languageChangesAtOnce,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.palette.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mockup's picture: the Lookly mark on a soft lavender circle, with
/// sparkles on either side. Decorative.
class _Emblem extends StatelessWidget {
  const _Emblem();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Center(
        child: SizedBox(
          width: 260,
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [context.palette.accentSoft, context.palette.backgroundClear]),
                ),
                child: const SizedBox.square(dimension: 150),
              ),
              const Image(
                image: AssetImage('assets/brand/mark.png'),
                width: 88,
                height: 88,
                filterQuality: FilterQuality.medium,
              ),
              Align(
                alignment: const Alignment(0.78, -0.85),
                child: SparkleCluster(size: 52, color: context.palette.accentVivid),
              ),
              Align(
                alignment: const Alignment(-0.72, 0.05),
                child: SparkleCluster(size: 28, color: context.palette.accentVivid, stars: [(0.5, 0.5, 0.45)]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
