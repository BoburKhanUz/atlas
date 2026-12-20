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
import '../domain/size_person.dart';
import '../domain/size_text.dart';
import '../providers.dart';

/// "O‘lcham pasporti" (docs/plan/BA1.md), opened from the profile: the
/// people whose sizes the user keeps, each with the sizes the measurements
/// give and a copy of them as text. Read afresh on every opening.
class SizesScreen extends ConsumerWidget {
  const SizesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(sizePeopleProvider);
    void retry() => ref.invalidate(sizePeopleProvider);
    // The form reads the passport again when it saves or deletes.
    void add() => context.push(AtlasRoutes.profileSizesNew);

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
                child: switch (people) {
                  AsyncValue(:final value?, hasError: false) when value.isEmpty => EmptyStateView(
                    glyph: LucideGlyph.ruler,
                    title: 'O‘lchamlaringizni bir marta kiriting',
                    message:
                        'Kiyim, shim, jinsi va oyoq kiyim o‘lchamlari tayyor bo‘ladi: do‘konda yoki '
                        'internetdan olishda adashmaysiz. Oilangizni ham qo‘shishingiz mumkin.',
                    actionLabel: 'O‘zimni qo‘shish',
                    actionGlyph: LucideGlyph.plus,
                    onAction: add,
                  ),
                  AsyncValue(:final value?, hasError: false) => _People(people: value, onAdd: add),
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

class _People extends StatelessWidget {
  const _People({required this.people, required this.onAdd});
  final List<SizePerson> people;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final full = people.length >= sizePassportMax;
    return FadedEdges(
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AtlasSpacing.screen,
          AtlasSpacing.lg,
          AtlasSpacing.screen,
          AtlasSpacing.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          for (final p in people) ...[_PersonCard(person: p), const SizedBox(height: AtlasCards.gap)],
          LooklyPillButton(
            tapKey: const Key('sizes.add'),
            label: 'Kishi qo‘shish',
            glyph: LucideGlyph.plus,
            filled: false,
            expand: true,
            onPressed: full ? null : onAdd,
          ),
          if (full)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs),
              child: Text(
                'O‘lcham pasportiga ko‘pi bilan $sizePassportMax kishi qo‘shiladi.',
                key: const Key('sizes.full'),
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
              ),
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

/// One person: who, the sizes (each "between two" says so), and the copy.
class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.person});
  final SizePerson person;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lines = sizeLines(person.sizes);
    final missing = missingFor(person);
    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: passportText(person)));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('O‘lchamlar nusxalandi')));
    }

    return LooklyCard(
      key: Key('sizes.person.${person.id}'),
      onTap: () => context.push(AtlasRoutes.profileSizesEdit(person.id)),
      padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasSpacing.xs, AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        person.name,
                        style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                      ),
                    ),
                    Text(personSubtitle(person), style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
                  ],
                ),
              ),
              if (lines.isNotEmpty)
                IconButton(
                  key: Key('sizes.copy.${person.id}'),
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
                key: Key('sizes.missing.${person.id}'),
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
