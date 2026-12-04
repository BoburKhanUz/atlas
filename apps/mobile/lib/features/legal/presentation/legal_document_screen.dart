import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart' show AtlasRoutes;
import '../../../core/design/tokens.dart';
import '../../../core/legal/legal_document_kind.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../data/legal_repository.dart';
import '../providers.dart';

/// One legal document (privacy policy or terms of use), readable signed in
/// or out: the register screen and the profile link here. The owner's mockup
/// `design/m5-legal-document.png`: the date pill, the draft notice, one card
/// per numbered section, the version at the end.
class LegalDocumentScreen extends ConsumerWidget {
  const LegalDocumentScreen({super.key, required this.kind});

  final LegalDocumentKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final legal = ref.watch(legalDocumentsProvider);
    void retry() => ref.invalidate(legalDocumentsProvider);
    return Scaffold(
      backgroundColor: AtlasColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                title: legal.value?.documents[kind]?.title ?? kind.label,
                backKey: const Key('legal.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.home),
              ),
              Expanded(
                child: switch (legal) {
                  AsyncData(:final value) when value.documents[kind] != null => _Document(
                    bundle: value,
                    document: value.documents[kind]!,
                  ),
                  AsyncData() => const EmptyStateView(glyph: LucideGlyph.fileQuestionMark, title: 'Hujjat topilmadi'),
                  AsyncError(error: NoNetworkFailure()) => OfflineStateView(onRetry: retry),
                  AsyncError(:final error) => ErrorStateView(
                    message: error is ApiFailure
                        ? error.userMessage
                        : 'Hujjatni yuklab bo‘lmadi. Qayta urinib ko‘ring.',
                    onRetry: retry,
                  ),
                  _ => const LoadingView(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 2026-10-17 → 17.10.2026
String formatLegalDate(String isoDate) {
  final parts = isoDate.split('-');
  return parts.length == 3 ? '${parts[2]}.${parts[1]}.${parts[0]}' : isoDate;
}

class _Document extends StatelessWidget {
  const _Document({required this.bundle, required this.document});

  final LegalBundle bundle;
  final LegalDocumentData document;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium?.copyWith(color: AtlasColors.ink);
    return FadedEdges(
      child: ListView(
        key: const Key('legal.document'),
        padding: EdgeInsets.fromLTRB(
          AtlasSpacing.screen,
          AtlasSpacing.md, // clear of the top fade
          AtlasSpacing.screen,
          AtlasSpacing.lg + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          DecoratedBox(
            key: const Key('legal.date'),
            // Lighter than the haze with a white edge, so it shows at the top
            // where the haze is the same lavender.
            decoration: BoxDecoration(
              color: AtlasColors.surface.withValues(alpha: 0.55),
              borderRadius: AtlasRadii.card,
              border: Border.all(color: AtlasColors.surface, width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
              child: Row(
                children: [
                  const LucideIcon(LucideGlyph.calendar, size: 26, color: AtlasColors.accentBright),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text(
                      'Kuchga kirish sanasi: ${formatLegalDate(bundle.effectiveDate)} · Versiya: ${bundle.version}',
                      style: body,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (bundle.draft) ...[
            const SizedBox(height: AtlasSpacing.md),
            DecoratedBox(
              key: const Key('legal.draft'),
              decoration: const BoxDecoration(color: AtlasColors.warningSoft, borderRadius: AtlasRadii.card),
              child: Padding(
                padding: const EdgeInsets.all(AtlasSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LucideIcon(LucideGlyph.fileWarning, size: 26, color: AtlasColors.warning),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Text(
                        'Loyiha: bu matnni hali yurist ko‘rib chiqmagan, u o‘zgarishi mumkin. '
                        'Kvadrat qavs ichidagi joylar keyinroq to‘ldiriladi.',
                        style: body?.copyWith(color: AtlasColors.warning),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          for (final (i, section) in document.sections.indexed) ...[
            const SizedBox(height: AtlasSpacing.md),
            _Section(key: Key('legal.section.$i'), index: i, section: section, style: body),
          ],
          const SizedBox(height: AtlasSpacing.lg),
          Text(
            'Versiya: ${bundle.version}',
            key: const Key('legal.version'),
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// A section card: the number in a lavender badge, the heading, the
/// paragraphs; a paragraph starting with [LegalSectionData.listItemPrefix]
/// is a list item with an accent bullet.
class _Section extends StatelessWidget {
  const _Section({super.key, required this.index, required this.section, required this.style});

  final int index;
  final LegalSectionData section;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final number = '${index + 1}';
    final numberStyle = text.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.accentBright);
    // 28 pt at text 1.0, growing with the number's own line.
    final badge = math.max(28.0, _lineHeight(numberStyle, scaler) + 10);
    final headingStyle = text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink);
    // One line of the heading and of the body, as the text scaler lays them
    // out (Android scales large text nonlinearly: size first, then height).
    final lineHeight = _lineHeight(headingStyle, scaler);
    final bodyLine = _lineHeight(style, scaler);
    return LooklyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Read as one header, "3. Heading"; the badge alone is not read.
          Semantics(
            key: Key('legal.heading.$index'),
            container: true,
            header: true,
            label: '$number. ${section.heading}',
            excludeSemantics: true,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final badgeBox = Container(
                  width: badge,
                  height: badge,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AtlasColors.accentSoft, shape: BoxShape.circle),
                  child: Text(number, maxLines: 1, style: numberStyle),
                );
                final heading = Text(section.heading, style: headingStyle);
                // Its longest word must fit beside the badge (narrow phone,
                // large text); otherwise the heading goes under the badge.
                final beside = constraints.maxWidth - badge - AtlasSpacing.sm;
                if (_longestWord(section.heading, headingStyle, scaler) > beside) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      badgeBox,
                      const SizedBox(height: AtlasSpacing.xs),
                      heading,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    badgeBox,
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Padding(
                        // Its first line level with the badge's number.
                        padding: EdgeInsets.only(top: (badge - lineHeight).clamp(0, double.infinity) / 2),
                        child: heading,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          for (final p in section.paragraphs)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs),
              child: p.startsWith(LegalSectionData.listItemPrefix)
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          // The dot centred on the first line.
                          height: bodyLine,
                          child: const Center(
                            child: SizedBox.square(
                              key: Key('legal.bullet'),
                              dimension: 6,
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: AtlasColors.accentBright, shape: BoxShape.circle),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(child: Text(p.substring(LegalSectionData.listItemPrefix.length), style: style)),
                      ],
                    )
                  : Text(p, style: style),
            ),
        ],
      ),
    );
  }
}

/// The width of [text]'s widest word in [style].
double _longestWord(String text, TextStyle? style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();
  final width = painter.minIntrinsicWidth;
  painter.dispose();
  return width;
}

/// The height of one line of [style] scaled by [scaler].
double _lineHeight(TextStyle? style, TextScaler scaler) {
  final size = style?.fontSize ?? 14;
  return scaler.scale(size) * (style?.height ?? 1);
}
