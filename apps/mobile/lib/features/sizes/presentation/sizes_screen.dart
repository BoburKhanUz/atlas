import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/size_passport.dart';
import '../domain/size_text.dart';
import '../providers.dart';

/// "O‘lcham pasporti" (docs/plan/BA1.md), opened from the profile: the
/// user's own sizes as their measurements give them, and a copy of them as
/// text. Read afresh on every opening.
class SizesScreen extends ConsumerWidget {
  const SizesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final passport = ref.watch(sizePassportProvider);
    void retry() => ref.invalidate(sizePassportProvider);
    // The form reads the passport again when it saves or deletes.
    void edit() => context.push(AtlasRoutes.profileSizesEdit);

    return Scaffold(
      backgroundColor: AtlasColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                title: 'O‘lcham pasporti',
                backKey: const Key('sizes.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: switch (passport) {
                  AsyncValue(:final value?, hasError: false) => _Passport(passport: value, onEdit: edit),
                  AsyncValue(hasValue: true, hasError: false) => EmptyStateView(
                    glyph: LucideGlyph.ruler,
                    title: 'O‘lchamlaringizni bir marta kiriting',
                    message:
                        'Kiyim, shim, jinsi va oyoq kiyim o‘lchamlaringiz tayyor bo‘ladi: do‘konda yoki '
                        'internetdan olishda adashmaysiz.',
                    actionLabel: 'O‘lchamlarni kiritish',
                    actionGlyph: LucideGlyph.plus,
                    onAction: edit,
                  ),
                  AsyncError(error: NoNetworkFailure()) => OfflineStateView(onRetry: retry),
                  AsyncError(:final error) => ErrorStateView(
                    message: error is ApiFailure
                        ? error.userMessage
                        : 'O‘lcham pasportini yuklab bo‘lmadi. Qayta urinib ko‘ring.',
                    onRetry: retry,
                  ),
                  _ => const LoadingView(items: 2),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Passport extends StatelessWidget {
  const _Passport({required this.passport, required this.onEdit});
  final SizePassport passport;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FadedEdges(
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AtlasSpacing.screen,
          AtlasSpacing.lg,
          AtlasSpacing.screen,
          AtlasSpacing.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _PassportCard(passport: passport, onEdit: onEdit),
          const SizedBox(height: AtlasCards.gap),
          LooklyPillButton(
            tapKey: const Key('sizes.edit'),
            label: 'O‘zgartirish',
            glyph: LucideGlyph.pencil,
            filled: false,
            expand: true,
            onPressed: onEdit,
          ),
          const SizedBox(height: AtlasSpacing.md),
          Row(
            key: const Key('sizes.note'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LucideIcon(LucideGlyph.info, size: 20, color: AtlasColors.accent),
              const SizedBox(width: AtlasSpacing.sm),
              Expanded(
                child: Text(sizeApproximateNote, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The sizes (each "between two" says so), what would add more, and the
/// copy.
class _PassportCard extends StatelessWidget {
  const _PassportCard({required this.passport, required this.onEdit});
  final SizePassport passport;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lines = sizeLines(passport.sizes);
    final missing = missingFor(passport);
    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: passportText(passport)));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('O‘lchamlar nusxalandi')));
    }

    return LooklyCard(
      key: const Key('sizes.card'),
      onTap: onEdit,
      padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasSpacing.xs, AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The title has the whole width so a large text never breaks it
          // inside a word; the actions sit on the body type's line.
          Padding(
            padding: const EdgeInsets.only(top: AtlasSpacing.xs, right: AtlasSpacing.sm),
            child: Semantics(
              header: true,
              child: Text(
                'Mening o‘lchamlarim',
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(passport.body.label, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
              ),
              if (lines.isNotEmpty)
                IconButton(
                  key: const Key('sizes.copy'),
                  tooltip: 'Nusxalash',
                  onPressed: copy,
                  icon: const LucideIcon(LucideGlyph.copy, size: 22, color: AtlasColors.accent),
                ),
              const ExcludeSemantics(
                child: Padding(
                  padding: EdgeInsets.only(right: AtlasSpacing.xs),
                  child: LucideIcon(LucideGlyph.chevronRight, size: 22, color: AtlasColors.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: AtlasSpacing.xs),
          for (final line in lines) _Line(line),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs, right: AtlasSpacing.sm),
              child: Text(
                lines.isEmpty
                    ? 'O‘lchamlarni kiriting: ${missing.map((m) => m.label.toLowerCase()).join(', ')}.'
                    : 'Yana: ${missing.map((m) => m.label.toLowerCase()).join(', ')}.',
                key: const Key('sizes.missing'),
                style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.line);
  final SizeLine line;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: AtlasSpacing.xxs, right: AtlasSpacing.sm),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AtlasSpacing.sm,
              children: [
                Text(line.label, style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary)),
                Text(
                  line.value,
                  style: text.bodyLarge?.copyWith(color: AtlasColors.ink, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            if (line.between)
              Text(
                sizeBetweenNote,
                style: text.bodySmall?.copyWith(color: AtlasColors.accent, fontWeight: FontWeight.w600),
              ),
          ],
        ),
      ),
    );
  }
}
