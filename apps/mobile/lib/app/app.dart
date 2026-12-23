import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/palette.dart';
import '../core/design/theme.dart';
import '../core/design/theme_preference.dart';
import '../core/design/tokens.dart';
import '../core/l10n/l10n.dart';
import '../core/l10n/language_rebuild.dart';
import '../core/language/providers.dart';
import '../core/session/signed_out_cleanup.dart';
import 'reminder/reminder_controller.dart';
import 'router.dart';

class AtlasApp extends ConsumerWidget {
  const AtlasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The morning reminder runs from the start, signed in or not: it
    // schedules for the signed-in user and removes the reminders at sign-out.
    ref.listen(reminderControllerProvider, (_, _) {});
    // At every sign-out the pictures of that account leave memory.
    ref.listen(signedOutCleanupProvider, (_, _) {});
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      // The app's own language (M3), never the phone's directly: it is
      // chosen on the first screen or in the profile.
      locale: ref.watch(appLanguageProvider).locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
      theme: AtlasTheme.light(),
      darkTheme: AtlasTheme.dark(),
      // The phone's appearance unless the user chose a look in the profile.
      themeMode: ref.watch(themePreferenceProvider).mode,
      // The look switches at once: the palette is not cross-faded.
      themeAnimationStyle: AnimationStyle.noAnimation,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        // Respect the user's text size up to twice the normal size (the main
        // screens are built and tested for it, M4).
        final media = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AtlasTheme.overlayOf(context.palette),
          child: MediaQuery(
            data: media.copyWith(textScaler: media.textScaler.clamp(maxScaleFactor: kAtlasMaxTextScale)),
            // Every screen follows a language change at once (docs/plan/M3.md).
            child: LanguageRebuild(child: child!),
          ),
        );
      },
    );
  }
}
