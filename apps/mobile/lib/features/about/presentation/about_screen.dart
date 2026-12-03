import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/config/app_version.dart';
import '../../../core/config/build_info.dart';
import '../../../core/design/tokens.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../legal/data/legal_repository.dart' show LegalDocumentKind;
import '../data/app_support.dart';
import '../providers.dart';

/// "Ilova haqida" (the owner's mockup `design/m5-about.jpg`, in the approved
/// screens' style): the mark, the app's version, how to reach Lookly (as the
/// server serves it: the owner sets each in the admin panel; a way not set
/// is not shown) and the legal documents.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final support = ref.watch(appSupportProvider);
    final version = AppVersion.tryParse(atlasAppVersion)?.toString();
    final bottom = MediaQuery.paddingOf(context).bottom;

    Future<void> open(Uri link) async {
      final opened = await ref.read(linkLauncherProvider)(link);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Havolani ochib bo‘lmadi. Keyinroq urinib ko‘ring.')));
      }
    }

    return Scaffold(
      backgroundColor: AtlasColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xxs, AtlasSpacing.screen, 0),
                child: LooklyCard(
                  padding: const EdgeInsets.fromLTRB(
                    AtlasSpacing.xxs,
                    AtlasSpacing.xxs,
                    AtlasSpacing.md,
                    AtlasSpacing.xxs,
                  ),
                  radius: const BorderRadius.all(Radius.circular(AtlasRadii.pill)),
                  child: Row(
                    children: [
                      RoundIconButton(
                        key: const Key('about.back'),
                        glyph: LucideGlyph.chevronLeft,
                        label: 'Orqaga',
                        onPressed: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
                      ),
                      const SizedBox(width: AtlasSpacing.xs),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Ilova haqida',
                            style: text.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AtlasColors.ink,
                              fontSize: 21,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    AtlasSpacing.screen,
                    AtlasSpacing.lg,
                    AtlasSpacing.screen,
                    AtlasSpacing.xl + bottom,
                  ),
                  children: [
                    const Center(child: _Mark()),
                    const SizedBox(height: AtlasSpacing.sm),
                    Text(
                      ['Shaxsiy AI stilist', if (version != null) 'Versiya $version'].join(' · '),
                      key: const Key('about.version'),
                      textAlign: TextAlign.center,
                      style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary),
                    ),
                    const SizedBox(height: AtlasSpacing.lg),
                    switch (support) {
                      AsyncData(:final value) when !value.isEmpty => _HelpCard(support: value, onOpen: open),
                      // Nothing set yet: no empty "Yordam" card.
                      AsyncData() => const SizedBox.shrink(),
                      AsyncError() => _HelpUnavailable(onRetry: () => ref.invalidate(appSupportProvider)),
                      _ => const _HelpLoading(),
                    },
                    _Section(
                      title: 'Huquqiy',
                      children: [
                        for (final (i, kind) in LegalDocumentKind.values.reversed.indexed)
                          LooklySettingsRow(
                            key: Key('about.${kind.name}'),
                            glyph: kind == LegalDocumentKind.privacy ? LucideGlyph.shieldCheck : LucideGlyph.fileText,
                            label: kind.label,
                            divider: i > 0,
                            onTap: () => context.push(AtlasRoutes.legal(kind)),
                          ),
                      ],
                    ),
                    const SizedBox(height: AtlasSpacing.lg),
                    Text(
                      '© ${DateTime.now().year} Lookly',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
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

/// The Lookly mark above its name, as in the mockup.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AtlasLogo.name,
      excludeSemantics: true,
      child: Column(
        children: [
          Image.asset('assets/brand/mark.png', width: 96, height: 96, filterQuality: FilterQuality.medium),
          const SizedBox(height: AtlasSpacing.xs),
          // Part of the mark: the system text size does not grow it (its
          // name is read out through the label above).
          Text(
            AtlasLogo.name,
            textScaler: TextScaler.noScaling,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AtlasColors.ink,
              fontSize: 44,
              letterSpacing: -1.6,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Yordam": the ways to reach Lookly that are set.
class _HelpCard extends StatelessWidget {
  const _HelpCard({required this.support, required this.onOpen});
  final AppSupport support;
  final Future<void> Function(Uri link) onOpen;

  @override
  Widget build(BuildContext context) {
    final rows = [
      if (support.telegramLink case final link?) ('about.telegram', LucideGlyph.send, 'Telegram orqali yozish', link),
      if (support.emailLink case final link?) ('about.email', LucideGlyph.mail, 'Email orqali yozish', link),
      if (support.faqLink case final link?) ('about.faq', LucideGlyph.circleHelp, 'Ko‘p so‘raladigan savollar', link),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: _Section(
        title: 'Yordam',
        children: [
          for (final (i, (key, glyph, label, link)) in rows.indexed)
            LooklySettingsRow(key: Key(key), glyph: glyph, label: label, divider: i > 0, onTap: () => onOpen(link)),
        ],
      ),
    );
  }
}

class _HelpLoading extends StatelessWidget {
  const _HelpLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: AtlasCards.gap),
    child: LooklyCard(
      child: SizedBox(
        height: 56,
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: AtlasColors.accent),
          ),
        ),
      ),
    ),
  );
}

/// The contacts could not be loaded: say so, with a retry.
class _HelpUnavailable extends StatelessWidget {
  const _HelpUnavailable({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AtlasCards.gap),
    child: _Section(
      title: 'Yordam',
      children: [
        LooklySettingsRow(
          key: const Key('about.retry'),
          glyph: LucideGlyph.refresh,
          label: 'Aloqa ma’lumotlarini yuklab bo‘lmadi. Qayta urinish',
          onTap: onRetry,
        ),
      ],
    ),
  );
}

/// A titled card of rows ("Yordam", "Huquqiy").
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LooklyCard(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.sm, AtlasSpacing.md, AtlasSpacing.sm, AtlasSpacing.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AtlasSpacing.xxs),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 20),
              ),
            ),
          ),
          const SizedBox(height: AtlasSpacing.xxs),
          ...children,
        ],
      ),
    );
  }
}
