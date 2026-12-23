import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/uzbek_date.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/support/providers.dart';
import '../../../core/support/support_contacts.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../maintenance_gate.dart';
import '../providers.dart';

/// The owner's maintenance mode is on (MaintenanceGate,
/// docs/plan/P0-app-policy.md): the owner's message, the expected end in
/// Tashkent time, how to reach Lookly and a button that checks again. While
/// it shows, it also checks every [checkEvery]; the app goes on by itself
/// when the mode ends, with the user still signed in.
class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key});

  static const checkEvery = Duration(seconds: 60);

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  /// What the last "Qayta tekshirish" found, while the screen stays.
  MaintenanceCheck? _result;
  late final Timer _every;

  @override
  void initState() {
    super.initState();
    _every = Timer.periodic(
      MaintenanceScreen.checkEvery,
      (_) => unawaited(ref.read(maintenanceGateProvider).checkNow()),
    );
  }

  @override
  void dispose() {
    _every.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final result = await ref.read(maintenanceGateProvider).checkNow();
    if (mounted) setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(maintenanceGateProvider);
    final text = Theme.of(context).textTheme;
    // Contacts are shown when the owner set any, or with a retry when they
    // could not be read; nothing while they load.
    final support = ref.watch(appSupportProvider);
    final showSupport = support.hasError || (support.value?.isEmpty == false);
    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: gate,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.xl),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: SizedBox.square(
                          dimension: 88,
                          child: DecoratedBox(
                            key: const Key('maintenance.icon'),
                            decoration: BoxDecoration(color: context.palette.accentSoft, shape: BoxShape.circle),
                            child: Center(
                              child: LucideIcon(LucideGlyph.wrench, size: 40, color: context.palette.accent),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.lg),
                      Semantics(
                        header: true,
                        child: Text(
                          'Texnik tanaffus',
                          key: const Key('maintenance.title'),
                          textAlign: TextAlign.center,
                          style: text.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.palette.ink,
                            fontSize: 26,
                          ),
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.sm),
                      Text(
                        gate.message ?? UserMessages.maintenance,
                        key: const Key('maintenance.message'),
                        textAlign: TextAlign.center,
                        style: text.bodyLarge?.copyWith(color: context.palette.textSecondary, height: 1.45),
                      ),
                      if (gate.endsAt case final end?) ...[
                        const SizedBox(height: AtlasSpacing.md),
                        Text(
                          'Taxminiy tugash vaqti: ${tashkentDayTime(end)} (Toshkent vaqti)',
                          key: const Key('maintenance.end'),
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w700),
                        ),
                      ],
                      const SizedBox(height: AtlasSpacing.lg),
                      if (_result case MaintenanceCheck.ongoing || MaintenanceCheck.failed) ...[
                        // AuthNotice is a live region: the result is read out.
                        AuthNotice(
                          key: const Key('maintenance.result'),
                          tone: _result == MaintenanceCheck.failed ? AuthNoticeTone.error : AuthNoticeTone.info,
                          message: _result == MaintenanceCheck.failed
                              ? 'Tekshirib bo‘lmadi. Internet aloqasini tekshirib, qayta urinib ko‘ring.'
                              : 'Texnik ishlar hali davom etmoqda. Ilova ular tugashi bilan o‘zi ochiladi.',
                        ),
                        const SizedBox(height: AtlasSpacing.sm),
                      ],
                      LooklyPillButton(
                        key: const Key('maintenance.check'),
                        label: 'Qayta tekshirish',
                        glyph: LucideGlyph.refresh,
                        expand: true,
                        loading: gate.checking,
                        onPressed: _check,
                      ),
                      if (showSupport) ...[
                        const SizedBox(height: AtlasSpacing.xl),
                        Text(
                          'Savollaringiz bo‘lsa, biz bilan bog‘laning:',
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                        ),
                        const SizedBox(height: AtlasSpacing.xxs),
                        const Center(child: SupportContactLinks(keyPrefix: 'maintenance.support')),
                      ],
                    ],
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
