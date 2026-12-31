import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../network/connectivity.dart';
import '../network/providers.dart';
import 'lucide_icon.dart';

/// A floating amber pill above the tab bar, inside the same margins, when
/// the device is offline or the API cannot be reached. Hidden while online
/// (and while unknown).
class NetworkBanner extends ConsumerWidget {
  const NetworkBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(networkStatusProvider).value ?? NetworkStatus.online;
    final (glyph, message) = switch (status) {
      NetworkStatus.online => (null, null),
      NetworkStatus.noNetwork => (LucideGlyph.wifiOff, context.l10n.offlineTitle),
      NetworkStatus.apiUnreachable => (LucideGlyph.cloudOff, context.l10n.bannerUnreachable),
    };
    return AnimatedSize(
      duration: AtlasMotion.of(context, AtlasMotion.normal),
      curve: AtlasMotion.curve,
      child: message == null || glyph == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xs),
              child: Semantics(
                liveRegion: true,
                child: DecoratedBox(
                  key: const Key('networkBanner'),
                  decoration: BoxDecoration(
                    color: context.palette.warningSoft,
                    borderRadius: BorderRadius.circular(AtlasRadii.pill),
                    border: Border.all(color: context.palette.hairline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xs),
                    child: Row(
                      children: [
                        LucideIcon(glyph, size: 18, color: context.palette.warning),
                        const SizedBox(width: AtlasSpacing.xs),
                        Expanded(
                          child: Text(
                            message,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: context.palette.warning, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
