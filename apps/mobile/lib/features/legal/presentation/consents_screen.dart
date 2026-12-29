import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consents.dart';
import '../../../core/legal/ai_consents_controller.dart';
import '../../../core/legal/legal_document_kind.dart';
import '../../../core/legal/providers.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/state_views.dart';

/// "Roziliklar" (Profile): the two AI consents, each with its own switch,
/// the words agreed to and when it was given or withdrawn
/// (docs/plan/A1-adults-and-consents.md).
class ConsentsScreen extends ConsumerStatefulWidget {
  const ConsentsScreen({super.key});

  @override
  ConsumerState<ConsentsScreen> createState() => _ConsentsScreenState();
}

class _ConsentsScreenState extends ConsumerState<ConsentsScreen> {
  @override
  void initState() {
    super.initState();
    // Read before, perhaps changed on another device since: asked again. The
    // first read of all starts by itself.
    if (ref.read(aiConsentsProvider).consents != null) {
      unawaited(Future.microtask(ref.read(aiConsentsProvider.notifier).refresh));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(aiConsentsProvider);
    ref.watch(legalDocumentsProvider); // the version a consent is given to
    final c = ref.read(aiConsentsProvider.notifier);
    final bottom = MediaQuery.paddingOf(context).bottom;

    Future<void> change(ConsentPurpose purpose, {required bool give}) async {
      unawaited(HapticFeedback.selectionClick());
      if (!give) {
        final confirmed = await showDialog<bool>(
          context: context,
          barrierColor: context.palette.scrim,
          builder: (context) => LooklyConfirmDialog(
            title: context.l10n.consentsWithdrawTitle,
            message: context.l10n.consentsWithdrawMessage,
            confirmLabel: context.l10n.consentsWithdraw,
            confirmKey: const Key('consents.withdraw'),
            destructive: true,
          ),
        );
        if (confirmed != true || !context.mounted) return;
      }
      final messenger = ScaffoldMessenger.of(context);
      final failure = give ? await c.give([purpose]) : await c.withdraw(purpose);
      if (failure != null) messenger.showSnackBar(SnackBar(content: Text(failure.userMessage)));
    }

    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                title: context.l10n.consentsTitle,
                backKey: const Key('consents.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: switch (s) {
                  AiConsentsState(:final consents?) => FadedEdges(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AtlasSpacing.screen,
                        AtlasSpacing.lg,
                        AtlasSpacing.screen,
                        AtlasSpacing.xl + bottom,
                      ),
                      children: [
                        Text(
                          context.l10n.consentsIntro,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
                        ),
                        const SizedBox(height: AtlasSpacing.md),
                        for (final purpose in ConsentPurpose.values) ...[
                          _ConsentCard(
                            purpose: purpose,
                            record: consents.of(purpose),
                            onChanged: s.changing ? null : (give) => change(purpose, give: give),
                          ),
                          const SizedBox(height: AtlasCards.gap),
                        ],
                        LooklyCard(
                          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                          child: LooklySettingsRow(
                            key: const Key('consents.privacy'),
                            glyph: LucideGlyph.shield,
                            label: LegalDocumentKind.privacy.label,
                            onTap: () => context.push(AtlasRoutes.legal(LegalDocumentKind.privacy)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AiConsentsState(:final failure?) => ErrorStateView(
                    key: const Key('consents.error'),
                    message: failure.userMessage,
                    onRetry: c.refresh,
                  ),
                  _ => const LoadingView(key: Key('consents.loading')),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One consent: its name and switch, the words agreed to, and its date.
class _ConsentCard extends StatelessWidget {
  const _ConsentCard({required this.purpose, required this.record, required this.onChanged});
  final ConsentPurpose purpose;
  final ConsentRecord record;

  /// Null while a change is being sent.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final status = switch (record) {
      ConsentRecord(granted: true, :final grantedAt?) => context.l10n.consentsGiven(fullDate(grantedAt.toLocal())),
      ConsentRecord(granted: false, :final withdrawnAt?) => context.l10n.consentsWithdrawn(
        fullDate(withdrawnAt.toLocal()),
      ),
      _ => context.l10n.consentsNotGiven,
    };
    return LooklyCard(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    purpose.title,
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: p.ink),
                  ),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Switch(
                  key: Key('consents.${purpose.name}'),
                  value: record.granted,
                  activeTrackColor: p.accent,
                  onChanged: onChanged,
                ),
              ],
            ),
            Text(purpose.sentence, style: text.bodyMedium?.copyWith(color: p.textSecondary)),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              status,
              key: Key('consents.${purpose.name}.status'),
              style: text.bodySmall?.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
