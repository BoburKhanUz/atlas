import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'premium_labels.dart';

/// Premium in the Profile (B11; owner's canvas, 2026-12-30): the dark row
/// that opens the paywall, with the trial it offers or the day the user's
/// Premium runs to. While the owner's payments switch is off, only a Premium
/// that still runs shows; otherwise nothing. It brings its own gap below it.
class PremiumProfileEntry extends ConsumerWidget {
  const PremiumProfileEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(subscriptionProvider.select((s) => s.entitlement));
    if (e == null || !(e.paymentsEnabled || e.isPremium)) return const SizedBox.shrink();
    final note = PremiumLabels.profileNote(e, ref.watch(premiumClockProvider)());
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    void open() => context.push(AtlasRoutes.premium);
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasSpacing.md),
      child: Semantics(
        key: const Key('profile.premium'),
        button: true,
        label: context.l10n.paywallTitle,
        value: note,
        onTap: open,
        excludeSemantics: true,
        child: Material(
          color: p.premium,
          borderRadius: AtlasRadii.card,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('profile.premium.open'),
            onTap: open,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xs),
                child: Row(
                  children: [
                    const LucideIcon(LucideGlyph.gem, size: 22, color: AtlasColors.premiumGem),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.paywallTitle,
                            style: text.titleMedium?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AtlasColors.onPremium,
                            ),
                          ),
                          Text(note, style: text.bodySmall?.copyWith(fontSize: 13, color: AtlasColors.onPremiumMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: AtlasSpacing.sm),
                    const LucideIcon(LucideGlyph.chevronRight, size: 20, color: AtlasColors.onPremiumMuted),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
