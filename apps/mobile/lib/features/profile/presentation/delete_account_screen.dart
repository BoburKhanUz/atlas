import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'delete_account_controller.dart';

/// What deleting the account removes, as the page lists it (the owner's
/// wording, 2026-12-04).
List<(LucideGlyph, String)> _lost(AppLocalizations l) => [
  (LucideGlyph.userRound, l.deleteLostProfile),
  (LucideGlyph.slidersHorizontal, l.deleteLostPreferences),
  (LucideGlyph.shirt, l.deleteLostWardrobe),
  (LucideGlyph.image, l.deleteLostPhotos),
  (LucideGlyph.sparkles, l.deleteLostOutfits),
  (LucideGlyph.messageCircle, l.deleteLostChats),
  (LucideGlyph.palette, l.deleteLostColor),
  (LucideGlyph.smartphone, l.deleteLostSessions),
];

/// Account deletion (the owner's mockup `design/m5-delete-account.png`): the
/// warning, what is lost, the typed confirmation, one DELETE; after a lost
/// answer, "Tekshirish" instead.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(deleteAccountControllerProvider);
    final c = ref.read(deleteAccountControllerProvider.notifier);
    final text = Theme.of(context).textTheme;
    // Sent, or confirmed and signing out: nothing on the page acts.
    final busy = s.phase == DeletePhase.deleting || s.phase == DeletePhase.deleted;
    // A lost answer, or "Tekshirish" re-sending after one (and its outcome).
    final unknown = s.phase == DeletePhase.unknown || (busy && s.checking);
    final matches = DeleteAccountController.confirmationMatches(_typed.text);

    final warning = [
      Center(
        child: SizedBox.square(
          key: const Key('delete.warning'),
          dimension: 88,
          child: DecoratedBox(
            decoration: BoxDecoration(color: context.palette.errorSoft, shape: BoxShape.circle),
            child: Center(child: LucideIcon(LucideGlyph.triangleAlert, size: 44, color: context.palette.error)),
          ),
        ),
      ),
      const SizedBox(height: AtlasSpacing.md),
      Semantics(
        header: true,
        child: Text(
          context.l10n.deleteIrreversible,
          textAlign: TextAlign.center,
          style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
        ),
      ),
      const SizedBox(height: AtlasSpacing.lg),
    ];

    final List<Widget> children;
    if (unknown) {
      children = [
        ...warning,
        LooklyNotice(
          key: const Key('delete.unknown'),
          glyph: LucideGlyph.circleHelp,
          liveRegion: true,
          message: context.l10n.deleteUnknown,
        ),
        const SizedBox(height: AtlasSpacing.lg),
        LooklyPillButton(
          key: const Key('delete.check'),
          label: context.l10n.deleteCheck,
          glyph: LucideGlyph.refresh,
          expand: true,
          loading: busy,
          onPressed: c.delete,
        ),
      ];
    } else {
      const none = OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none);
      // Red once the word is typed: the next tap deletes.
      final edge = matches
          ? OutlineInputBorder(
              borderRadius: AtlasRadii.control,
              borderSide: BorderSide(color: context.palette.error, width: 1.5),
            )
          : none;
      children = [
        ...warning,
        LooklyCard(
          key: const Key('delete.explanation'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.deleteListLead,
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
              ),
              const SizedBox(height: AtlasSpacing.xs),
              for (final (i, (glyph, label)) in _lost(context.l10n).indexed)
                DecoratedBox(
                  key: Key('delete.lost.$i'),
                  decoration: BoxDecoration(
                    border: i == _lost(context.l10n).length - 1
                        ? null
                        : Border(bottom: BorderSide(color: context.palette.hairline)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
                    child: Row(
                      children: [
                        LucideIcon(glyph, size: 22, color: context.palette.accentVivid),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(
                          child: Text(label, style: text.bodyMedium?.copyWith(color: context.palette.ink)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        // The field reads this line as its name (below).
        ExcludeSemantics(
          child: Text.rich(
            TextSpan(
              // The prompt around the word, the word itself in bold.
              children: spansAround(
                context.l10n.deleteTypePrompt,
                TextSpan(
                  text: context.l10n.quoted(deleteConfirmationWord),
                  style: TextStyle(fontWeight: FontWeight.w800, color: context.palette.ink),
                ),
              ),
            ),
            style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
        ),
        const SizedBox(height: AtlasSpacing.xs),
        Semantics(
          label: context.l10n.deleteTypeLabel(deleteConfirmationWord),
          child: TextField(
            key: const Key('delete.typed'),
            controller: _typed,
            enabled: !busy,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            style: text.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: busy ? context.palette.textSecondary : context.palette.ink,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: matches ? context.palette.surface : context.palette.lilac,
              border: edge,
              enabledBorder: edge,
              disabledBorder: edge,
              focusedBorder: matches
                  ? edge
                  : OutlineInputBorder(
                      borderRadius: AtlasRadii.control,
                      borderSide: BorderSide(color: context.palette.accentVivid, width: 1.5),
                    ),
            ),
          ),
        ),
        if (s.phase == DeletePhase.failed) ...[
          const SizedBox(height: AtlasSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              s.failure?.userMessage ?? context.l10n.deleteFailed,
              key: const Key('delete.failed'),
              style: text.bodyMedium?.copyWith(color: context.palette.error, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ];
    }

    final pill = LooklyPillButton(
      key: const Key('delete.confirm'),
      label: context.l10n.deleteForGood,
      glyph: LucideGlyph.trash,
      danger: true,
      expand: true,
      loading: busy,
      onPressed: matches ? () => c.delete(typed: _typed.text) : null,
    );
    // The red pill stays on screen under the page (keyboard up included).
    // With large text it would take the room the field needs, leaving a
    // disabled button in view and the field that enables it out of view:
    // there it is part of the page, right after the field. After a lost
    // answer "Tekshirish" sits under its card instead.
    final inPage = MediaQuery.textScalerOf(context).scale(10) > 13;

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
                  title: context.l10n.profileDeleteAccount,
                  backKey: const Key('delete.back'),
                  onBack: busy ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
                ),
                Expanded(
                  child: FadedEdges(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AtlasSpacing.screen,
                        AtlasSpacing.md,
                        AtlasSpacing.screen,
                        AtlasSpacing.md + (unknown || inPage ? MediaQuery.paddingOf(context).bottom : 0),
                      ),
                      children: [
                        ...children,
                        if (!unknown && inPage) ...[const SizedBox(height: AtlasSpacing.md), pill],
                      ],
                    ),
                  ),
                ),
                if (!unknown && !inPage)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AtlasSpacing.screen,
                      AtlasSpacing.xs,
                      AtlasSpacing.screen,
                      AtlasSpacing.md + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: pill,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
