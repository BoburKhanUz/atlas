import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../providers.dart';
import '../store_link.dart';

/// This app is older than the server serves (AppUpdateGate): the only way
/// on is the store. Built to the owner's mockup (apps/mobile/design/
/// m7-update-required.jpg). The user stays signed in, so after the update
/// the app opens where they were.
class UpdateScreen extends ConsumerStatefulWidget {
  const UpdateScreen({super.key});

  @override
  ConsumerState<UpdateScreen> createState() => _UpdateScreenState();
}

/// "Versiya 0.1.0 → 1.2.0", or only this app's version while the one needed
/// is unknown.
String? _versionLine(String? current, String? minimum) => switch ((current, minimum)) {
  (null, _) => null,
  (final c?, null) => 'Versiya $c',
  (final c?, final m?) => 'Versiya $c → $m',
};

class _UpdateScreenState extends ConsumerState<UpdateScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _open(Uri link, {required String store}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var opened = false;
    try {
      opened = await ref.read(linkLauncherProvider)(link);
      if (!opened) AppLog.warn('the store page did not open (no app took the link)');
    } on Object catch (error) {
      // Logged by type only: the message may name the device's apps.
      AppLog.warn('the store page did not open (${error.runtimeType})');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!opened) _error = '$store ochilmadi. Uni o‘zingiz oching va Lookly’ni yangilang.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(appUpdateGateProvider);
    final platform = Theme.of(context).platform;
    final store = platform == TargetPlatform.iOS ? 'App Store' : 'Google Play';
    return ListenableBuilder(
      // The version needed and the store link can arrive after the screen opens.
      listenable: gate,
      builder: (context, _) {
        final link = storeLinkFor(platform, server: gate.serverStoreLink);
        return IllustratedPage(
          illustration: 'assets/illustrations/update.webp',
          illustrationKey: const Key('update.illustration'),
          title: 'Yangi versiya chiqdi',
          message: link != null
              ? 'Lookly’dan foydalanishda davom etish uchun ilovani yangilang. Bu bir daqiqa vaqt oladi.'
              : 'Lookly’dan foydalanishda davom etish uchun ilovani App Store’da yangilang.',
          bottom: [
            if (_error != null) AuthNotice(key: const Key('update.error'), message: _error!),
            if (link != null)
              LooklyPillButton(
                key: const Key('update.store'),
                label: 'Yangilash',
                expand: true,
                loading: _busy,
                onPressed: () => _open(link, store: store),
              ),
            if (_versionLine(gate.currentVersion, gate.minimumVersion) case final version?) ...[
              const SizedBox(height: AtlasSpacing.md),
              Text(
                version,
                key: const Key('update.version'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
              ),
            ],
          ],
        );
      },
    );
  }
}
