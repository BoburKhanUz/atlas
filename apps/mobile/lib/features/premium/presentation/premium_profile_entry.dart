import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/purchase_flow.dart';
import '../providers.dart';
import 'premium_labels.dart';

/// Premium on the Profile tab (B11): the user's Premium ("Bepul", or the day
/// it runs to) opening the paywall, and "Xaridlarni tiklash" where the phone
/// has a store. While the owner's payments switch is off, only a Premium
/// that still runs shows (with its end date; nothing to buy or restore);
/// otherwise nothing. It brings its own gap below it.
class PremiumProfileEntry extends ConsumerStatefulWidget {
  const PremiumProfileEntry({super.key});

  @override
  ConsumerState<PremiumProfileEntry> createState() => _PremiumProfileEntryState();
}

class _PremiumProfileEntryState extends ConsumerState<PremiumProfileEntry> {
  Future<void> _restore() async {
    final messenger = ScaffoldMessenger.of(context);
    final purchase = ref.read(premiumPurchaseProvider.notifier);
    await purchase.restore();
    if (!mounted) return;
    final outcome = ref.read(premiumPurchaseProvider).outcome;
    if (outcome == null) return;
    messenger.showSnackBar(
      SnackBar(key: const Key('profile.premium.result'), content: Text(PremiumLabels.outcome(outcome))),
    );
    purchase.clearOutcome();
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(subscriptionProvider.select((s) => s.entitlement));
    if (e == null || !(e.paymentsEnabled || e.isPremium)) return const SizedBox.shrink();
    final now = ref.watch(premiumClockProvider)();
    final store = ref.watch(storeBillingProvider).platform;
    final restoring = ref.watch(premiumPurchaseProvider.select((f) => f.step == PurchaseStep.restoring));
    final busy = ref.watch(premiumPurchaseProvider.select((f) => f.busy));
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: LooklyCard(
        key: const Key('profile.premium'),
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
        child: Column(
          children: [
            LooklySettingsRow(
              key: const Key('profile.premium.open'),
              glyph: LucideGlyph.gem,
              label: context.l10n.paywallTitle,
              value: PremiumLabels.profileValue(e, now),
              onTap: () => context.push(AtlasRoutes.premium),
            ),
            // The server takes no purchase while payments are off.
            if (store != null && e.paymentsEnabled)
              LooklySettingsRow(
                key: const Key('profile.premium.restore'),
                glyph: LucideGlyph.refresh,
                label: context.l10n.paywallRestore,
                divider: true,
                loading: restoring,
                onTap: busy ? null : _restore,
              ),
          ],
        ),
      ),
    );
  }
}
