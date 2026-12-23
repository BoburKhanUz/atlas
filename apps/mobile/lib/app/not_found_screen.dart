import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/palette.dart';
import '../core/navigation/routes.dart';
import '../core/widgets/lucide_icon.dart';
import '../core/widgets/state_views.dart';

/// An address the app does not know (an old or mistyped link): said in
/// Uzbek, with the way home. Home sends a signed-out user on to sign-in.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    body: DecoratedBox(
      decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
      child: SizedBox.expand(
        child: SafeArea(
          child: EmptyStateView(
            glyph: LucideGlyph.searchX,
            title: 'Sahifa topilmadi',
            message: 'Havola eskirgan yoki noto‘g‘ri bo‘lishi mumkin.',
            actionLabel: 'Bosh sahifaga',
            actionGlyph: LucideGlyph.house,
            onAction: () => context.go(AtlasRoutes.home),
          ),
        ),
      ),
    ),
  );
}
