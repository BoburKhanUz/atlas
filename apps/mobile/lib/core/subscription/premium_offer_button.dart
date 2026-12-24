import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../navigation/routes.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/lucide_icon.dart';
import 'providers.dart';

/// "Premium’ni ko‘rish": opens the paywall from a feature refused to a free
/// user (PREMIUM_REQUIRED, WARDROBE_LIMIT_REACHED). Shown only while
/// [premiumOfferProvider] holds (payments on, the user free); otherwise
/// nothing, so with payments off the refusal looks exactly as before B11.
/// Never a website link (store rules).
class PremiumOfferButton extends ConsumerWidget {
  const PremiumOfferButton({super.key = const Key('premium.offer'), this.filled = true, this.topGap = 0});

  /// The violet main pill, or the white one (on a violet card).
  final bool filled;

  /// Room above it when it shows (none when it does not).
  final double topGap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(premiumOfferProvider)) return const SizedBox.shrink();
    final label = context.l10n.premiumSeeOffer;
    return Padding(
      padding: EdgeInsets.only(top: topGap),
      child: PillWholeWords(
        label: label,
        child: LooklyPillButton(
          tapKey: const Key('premium.offer.tap'),
          label: label,
          glyph: LucideGlyph.gem,
          filled: filled,
          expand: true,
          onPressed: () => context.push(AtlasRoutes.premium),
        ),
      ),
    );
  }
}
