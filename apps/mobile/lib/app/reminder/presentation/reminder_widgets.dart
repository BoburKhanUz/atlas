import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/reminder.dart';
import '../reminder_controller.dart';

/// The lavender tile with the bell, as on the settings rows.
class _BellTile extends StatelessWidget {
  const _BellTile();

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(color: context.palette.accentSoft, borderRadius: BorderRadius.circular(AtlasRadii.md)),
    child: Center(child: LucideIcon(LucideGlyph.bell, size: 22, color: context.palette.accent)),
  );
}

/// Home's card, shown once (docs/plan/G3.md, Solution 6): "Yoqish" asks for
/// the phone's permission and turns the reminder on (when refused, Profile
/// says why and opens the phone's settings); "Keyinroq" hides the card for
/// good. Nothing while it is answered.
class ReminderCard extends ConsumerWidget {
  const ReminderCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(reminderControllerProvider);
    if (!s.cardVisible) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final c = ref.read(reminderControllerProvider.notifier);

    Future<void> enable() async {
      unawaited(HapticFeedback.selectionClick());
      final messenger = ScaffoldMessenger.of(context);
      final message = switch (await c.enableFromCard()) {
        ReminderEnableResult.enabled => 'Ertalabki eslatma yoqildi: har kuni ${s.settings.time.label} da.',
        ReminderEnableResult.refused => 'Bildirishnomalarga ruxsat berilmadi. Ruxsatni Profil bo‘limidagi "Sozlamalarni ochish" orqali berishingiz mumkin.',
        ReminderEnableResult.none => null,
      };
      if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: LooklyCard(
        key: const Key('reminder.card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _BellTile(),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Har kuni ertalab ${s.settings.time.label} da eslatamizmi?',
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                      ),
                      const SizedBox(height: AtlasSpacing.xxs),
                      Text(
                        'Bugungi obrazingizni yoki obraz tanlashni eslatamiz.',
                        style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AtlasSpacing.sm),
            Wrap(
              spacing: AtlasSpacing.xs,
              runSpacing: AtlasSpacing.xs,
              alignment: WrapAlignment.end,
              children: [
                LooklyPillButton(
                  tapKey: const Key('reminder.card.later'),
                  label: 'Keyinroq',
                  filled: false,
                  onPressed: s.busy ? null : c.dismissCard,
                ),
                LooklyPillButton(
                  tapKey: const Key('reminder.card.enable'),
                  label: 'Yoqish',
                  glyph: LucideGlyph.bell,
                  loading: s.busy,
                  onPressed: s.busy ? null : enable,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Profile's "Ertalabki eslatma": on or off, the time, and why nothing
/// comes when the phone does not allow notifications. It brings its own gap
/// below it, so nothing is left while it is not loaded.
class ReminderSetting extends ConsumerWidget {
  const ReminderSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(reminderControllerProvider);
    if (!s.loaded) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final c = ref.read(reminderControllerProvider.notifier);
    final on = s.settings.enabled;
    final rowLabel = text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink, fontSize: 17);

    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: LooklyCard(
        key: const Key('reminder.setting'),
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Row(
                  children: [
                    const _BellTile(),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(child: Text('Ertalabki eslatma', style: rowLabel)),
                    Switch(
                      key: const Key('reminder.switch'),
                      value: on,
                      activeTrackColor: context.palette.accent,
                      onChanged: s.busy
                          ? null
                          : (v) {
                              unawaited(HapticFeedback.selectionClick());
                              unawaited(c.setEnabled(v));
                            },
                    ),
                  ],
                ),
              ),
            ),
            if (on) ...[
              Divider(height: 1, thickness: 1, color: context.palette.hairline, indent: 56),
              Semantics(
                button: true,
                label: 'Eslatma vaqti, ${s.settings.time.label}',
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('reminder.time'),
                  borderRadius: BorderRadius.circular(AtlasCards.inner),
                  onTap: () => _chooseTime(context, ref),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 60),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Center(child: LucideIcon(LucideGlyph.clock, size: 22, color: context.palette.accent)),
                        ),
                        const SizedBox(width: AtlasSpacing.sm),
                        Expanded(child: Text('Vaqti', style: rowLabel)),
                        Text(
                          s.settings.time.label,
                          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.accent),
                        ),
                        const SizedBox(width: AtlasSpacing.xxs),
                        LucideIcon(LucideGlyph.chevronRight, color: context.palette.ink),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (s.blocked)
              Padding(
                padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
                child: LooklyNotice(
                  key: const Key('reminder.blocked'),
                  compact: true,
                  message:
                      'Telefon sozlamalarida Lookly bildirishnomalari o‘chirilgan, shuning uchun eslatma kelmaydi. '
                      'Ularni sozlamalarda yoqing.',
                  actions: [
                    LooklyNoticeAction(
                      key: const Key('reminder.openSettings'),
                      label: 'Sozlamalarni ochish',
                      onPressed: c.openSettings,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseTime(BuildContext context, WidgetRef ref) async {
    unawaited(HapticFeedback.selectionClick());
    final current = ref.read(reminderControllerProvider).settings.time;
    final chosen = await showModalBottomSheet<ReminderTime>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      barrierColor: context.palette.scrim,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (context) => _TimeSheet(current: current),
    );
    // The screen can be gone meanwhile (the session ended while the sheet was open).
    if (chosen != null && context.mounted) await ref.read(reminderControllerProvider.notifier).setTime(chosen);
  }
}

class _TimeSheet extends StatelessWidget {
  const _TimeSheet({required this.current});
  final ReminderTime current;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      child: Column(
        key: const Key('reminder.timeSheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xs),
            child: Text(
              'Eslatma vaqti',
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md),
              children: [
                for (final t in ReminderTime.choices)
                  Semantics(
                    button: true,
                    selected: t == current,
                    label: t.label,
                    excludeSemantics: true,
                    child: InkWell(
                      key: Key('reminder.time.${t.label}'),
                      borderRadius: BorderRadius.circular(AtlasCards.inner),
                      onTap: () => Navigator.of(context).pop(t),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.label,
                                style: text.titleMedium?.copyWith(
                                  fontWeight: t == current ? FontWeight.w800 : FontWeight.w600,
                                  color: t == current ? context.palette.accent : context.palette.ink,
                                ),
                              ),
                            ),
                            if (t == current) LucideIcon(LucideGlyph.check, color: context.palette.accent),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
