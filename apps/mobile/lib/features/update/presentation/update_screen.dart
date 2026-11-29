import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/widgets/atlas_button.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../providers.dart';
import '../store_link.dart';

/// This app is older than the server serves (AppUpdateGate): the only way
/// on is the store. The user stays signed in, so after the update the app
/// opens where they were.
class UpdateScreen extends ConsumerStatefulWidget {
  const UpdateScreen({super.key});

  @override
  ConsumerState<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends ConsumerState<UpdateScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _open(Uri link) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var opened = false;
    try {
      opened = await ref.read(storeLauncherProvider)(link);
      if (!opened) AppLog.warn('the store page did not open (no app took the link)');
    } on Object catch (error) {
      // Logged by type only: the message may name the device's apps.
      AppLog.warn('the store page did not open (${error.runtimeType})');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!opened) _error = 'Google Play ochilmadi. Uni o‘zingiz oching va Lookly’ni yangilang.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final link = storeLinkFor(Theme.of(context).platform);
    return AuthFormScaffold(
      compactHero: true,
      title: 'Yangi versiya chiqdi',
      subtitle: link != null
          ? 'Lookly’ning bu versiyasi endi ishlamaydi. Davom etish uchun ilovani Google Play’da yangilang.'
          : 'Lookly’ning bu versiyasi endi ishlamaydi. Davom etish uchun ilovani App Store’da yangilang.',
      children: [
        if (_error != null) AuthNotice(key: const Key('update.error'), message: _error!),
        if (link != null)
          AtlasButton(
            key: const Key('update.store'),
            label: 'Google Play’da yangilash',
            loading: _busy,
            onPressed: () => _open(link),
          ),
      ],
    );
  }
}
