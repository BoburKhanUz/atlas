import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart' show AtlasRoutes;
import '../../../core/design/tokens.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'delete_account_controller.dart';

/// What deleting the account removes, as the page lists it (the owner's
/// wording, 2026-12-04).
const _lost = [
  (LucideGlyph.userRound, 'Profil ma’lumotlaringiz'),
  (LucideGlyph.slidersHorizontal, 'Afzalliklaringiz'),
  (LucideGlyph.shirt, 'Garderobingiz'),
  (LucideGlyph.image, 'Garderobdagi barcha rasmlar'),
  (LucideGlyph.sparkles, 'Barcha obrazlaringiz'),
  (LucideGlyph.messageCircle, 'Stilist bilan barcha suhbatlar'),
  (LucideGlyph.palette, 'Rang profilingiz'),
  (LucideGlyph.smartphone, 'Barcha qurilmalardagi sessiyalar'),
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
      const Center(
        child: SizedBox.square(
          key: Key('delete.warning'),
          dimension: 88,
          child: DecoratedBox(
            decoration: BoxDecoration(color: AtlasColors.errorSoft, shape: BoxShape.circle),
            child: Center(child: LucideIcon(LucideGlyph.triangleAlert, size: 44, color: AtlasColors.error)),
          ),
        ),
      ),
      const SizedBox(height: AtlasSpacing.md),
      Semantics(
        header: true,
        child: Text(
          'Bu amalni qaytarib bo‘lmaydi',
          textAlign: TextAlign.center,
          style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
        ),
      ),
      const SizedBox(height: AtlasSpacing.lg),
    ];

    final List<Widget> children;
    if (unknown) {
      children = [
        ...warning,
        DecoratedBox(
          key: const Key('delete.unknown'),
          decoration: const BoxDecoration(color: AtlasColors.warningSoft, borderRadius: AtlasRadii.card),
          child: Padding(
            padding: const EdgeInsets.all(AtlasSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LucideIcon(LucideGlyph.circleHelp, size: 26, color: AtlasColors.warning),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Javob kelmadi: hisob o‘chirildimi — noma’lum. “Tekshirish” so‘rovni yana yuboradi; '
                      'hisob allaqachon o‘chgan bo‘lsa, buni tasdiqlaydi.',
                      style: text.bodyMedium?.copyWith(color: AtlasColors.warning),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        LooklyPillButton(
          key: const Key('delete.check'),
          label: 'Tekshirish',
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
          ? const OutlineInputBorder(
              borderRadius: AtlasRadii.control,
              borderSide: BorderSide(color: AtlasColors.error, width: 1.5),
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
                'Hisobingiz darhol va butunlay o‘chiriladi:',
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
              ),
              const SizedBox(height: AtlasSpacing.xs),
              for (final (i, (glyph, label)) in _lost.indexed)
                DecoratedBox(
                  key: Key('delete.lost.$i'),
                  decoration: BoxDecoration(
                    border: i == _lost.length - 1
                        ? null
                        : const Border(bottom: BorderSide(color: AtlasColors.hairline)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
                    child: Row(
                      children: [
                        LucideIcon(glyph, size: 22, color: AtlasColors.accentBright),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(
                          child: Text(label, style: text.bodyMedium?.copyWith(color: AtlasColors.ink)),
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
            const TextSpan(
              children: [
                TextSpan(text: 'Tasdiqlash uchun '),
                TextSpan(
                  text: '“$deleteConfirmationWord”',
                  style: TextStyle(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                ),
                TextSpan(text: ' deb yozing:'),
              ],
            ),
            style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
          ),
        ),
        const SizedBox(height: AtlasSpacing.xs),
        Semantics(
          label: 'Tasdiqlash uchun “$deleteConfirmationWord” deb yozing',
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
              color: busy ? AtlasColors.textSecondary : AtlasColors.ink,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: matches ? AtlasColors.surface : AtlasColors.lilac,
              border: edge,
              enabledBorder: edge,
              disabledBorder: edge,
              focusedBorder: matches
                  ? edge
                  : const OutlineInputBorder(
                      borderRadius: AtlasRadii.control,
                      borderSide: BorderSide(color: AtlasColors.accentBright, width: 1.5),
                    ),
            ),
          ),
        ),
        if (s.phase == DeletePhase.failed) ...[
          const SizedBox(height: AtlasSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              s.failure?.userMessage ?? 'Hisob o‘chirilmadi.',
              key: const Key('delete.failed'),
              style: text.bodyMedium?.copyWith(color: AtlasColors.error, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ];
    }

    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: AtlasColors.background,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                LooklyTopBar(
                  title: 'Hisobni o‘chirish',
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
                        AtlasSpacing.md + (unknown ? MediaQuery.paddingOf(context).bottom : 0),
                      ),
                      children: children,
                    ),
                  ),
                ),
                // The red pill stays on screen (keyboard up, large text); after a
                // lost answer "Tekshirish" sits under its card instead.
                if (!unknown)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AtlasSpacing.screen,
                      AtlasSpacing.xs,
                      AtlasSpacing.screen,
                      AtlasSpacing.md + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: LooklyPillButton(
                      key: const Key('delete.confirm'),
                      label: 'Hisobni butunlay o‘chirish',
                      glyph: LucideGlyph.trash,
                      danger: true,
                      expand: true,
                      loading: busy,
                      onPressed: matches ? () => c.delete(typed: _typed.text) : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
