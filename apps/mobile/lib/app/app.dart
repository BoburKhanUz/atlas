import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/theme.dart';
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
      title: 'Lookly',
      debugShowCheckedModeBanner: false,
      theme: AtlasTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        // Respect the user's text size, but cap it so layouts stay usable.
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: media.textScaler.clamp(maxScaleFactor: 1.6)),
          child: child!,
        );
      },
    );
  }
}
