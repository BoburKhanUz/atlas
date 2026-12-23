import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_version.dart';
import '../../../core/config/build_info.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/legal_document_kind.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/support/app_support.dart';
import '../../../core/support/providers.dart';
import '../../../core/support/support_links.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_mark.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart';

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

    Future<void> open(Uri link) => openSupportLink(context, ref, link);

    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // The pushed pages' header (round back button, centred title),
              // as in the mockup.
              LooklyTopBar(
                title: context.l10n.aboutTitle,
                backKey: const Key('about.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: FadedEdges(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      AtlasSpacing.screen,
                      AtlasSpacing.lg,
                      AtlasSpacing.screen,
                      AtlasSpacing.xl + bottom,
                    ),
                    children: [
                      const Center(child: LooklyMark()),
                      const SizedBox(height: AtlasSpacing.sm),
                      Text(
                        // The dot and "Versiya 0.1.0" stay together (no-break
                        // spaces): a narrow line breaks before the dot.
                        [
                          context.l10n.aboutTagline,
                          if (version != null)
                            '·\u00A0${context.l10n.updateVersion(version).replaceAll(' ', '\u00A0')}',
                        ].join(' '),
                        key: const Key('about.version'),
                        textAlign: TextAlign.center,
                        style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
                      ),
                      const SizedBox(height: AtlasSpacing.lg),
                      switch (support) {
                        AsyncData(:final value) when !value.isEmpty => _HelpCard(support: value, onOpen: open),
                        // Nothing set yet: no empty "Yordam" card.
                        AsyncData() => const SizedBox.shrink(),
                        AsyncError(:final isLoading) => _HelpUnavailable(
                          retrying: isLoading,
                          onRetry: () => ref.invalidate(appSupportProvider),
                        ),
                        _ => const _HelpLoading(),
                      },
                      _Section(
                        title: context.l10n.aboutLegal,
                        children: [
                          for (final (i, kind) in const [LegalDocumentKind.terms, LegalDocumentKind.privacy].indexed)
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
                        style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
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
    final rows = supportLinks(support);
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: _Section(
        title: context.l10n.aboutHelp,
        children: [
          for (final (i, row) in rows.indexed)
            LooklySettingsRow(
              key: Key('about.${row.name}'),
              glyph: row.glyph,
              label: row.label,
              divider: i > 0,
              onTap: () => onOpen(row.link),
            ),
        ],
      ),
    );
  }
}

/// While the contacts load: the "Yordam" card's shape (a title and two
/// rows), so the page does not jump when they arrive; read out once.
class _HelpLoading extends StatelessWidget {
  const _HelpLoading();

  @override
  Widget build(BuildContext context) => Padding(
    key: const Key('about.loading'),
    padding: const EdgeInsets.only(bottom: AtlasCards.gap),
    child: Semantics(
      label: context.l10n.wardrobeLoading,
      liveRegion: true,
      child: LooklyCard(
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.sm, AtlasSpacing.md, AtlasSpacing.sm, AtlasSpacing.xxs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: AtlasSpacing.xxs),
              child: Skeleton(width: 96, height: 20),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            for (final width in const [190.0, 150.0])
              SizedBox(
                height: 60,
                child: Row(
                  children: [
                    const Skeleton(width: 44, height: 44, radius: 12),
                    const SizedBox(width: AtlasSpacing.sm),
                    Skeleton(width: width),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The contacts could not be loaded: say so, with a retry.
class _HelpUnavailable extends StatelessWidget {
  const _HelpUnavailable({required this.retrying, required this.onRetry});

  /// A retry is loading: the row shows it and takes no second tap.
  final bool retrying;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AtlasCards.gap),
    child: _Section(
      title: context.l10n.aboutHelp,
      children: [
        LooklySettingsRow(
          key: const Key('about.retry'),
          glyph: LucideGlyph.refresh,
          label: context.l10n.aboutHelpFailed,
          loading: retrying,
          onTap: retrying ? null : onRetry,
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
                    ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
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
