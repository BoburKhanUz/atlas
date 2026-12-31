import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../l10n/l10n.dart';
import '../navigation/routes.dart';
import '../session/providers.dart';
import 'lucide_icon.dart';

/// The way to the profile at the top right of the four tabs: a violet round
/// with the first letter of the user's name, or a person while there is no
/// name. 44 pt to the eye, 48 pt to tap; the letter does not grow with the
/// text size, as an icon does not.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(authStateProvider.select((s) => s.user?.name?.trim()));
    void open() => context.push(AtlasRoutes.profile);
    return Semantics(
      button: true,
      label: context.l10n.profileTitle,
      onTap: open,
      excludeSemantics: true,
      child: Tooltip(
        message: context.l10n.profileTitle,
        excludeFromSemantics: true,
        child: SizedBox.square(
          dimension: 48,
          child: Material(
            type: MaterialType.transparency,
            child: InkResponse(
              key: const Key('profile.open'),
              radius: 24,
              onTap: open,
              child: Center(
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: context.palette.accentFill),
                  child: name == null || name.isEmpty
                      ? LucideIcon(LucideGlyph.userRound, size: 22, color: context.palette.onAccent)
                      : Text(
                          name.characters.first.toUpperCase(),
                          textScaler: TextScaler.noScaling,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: context.palette.onAccent, fontWeight: FontWeight.w800),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
