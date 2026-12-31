import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_settings_row.dart';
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
      final l = context.l10n;
      final message = switch (await c.enableFromCard()) {
        ReminderEnableResult.enabled => l.reminderEnabled(s.settings.time.label),
        ReminderEnableResult.refused => l.reminderRefused,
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
                        context.l10n.reminderAsk(s.settings.time.label),
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                      ),
                      const SizedBox(height: AtlasSpacing.xxs),
                      Text(
                        context.l10n.reminderAskBody,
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
                  label: context.l10n.reminderLater,
                  filled: false,
                  onPressed: s.busy ? null : c.dismissCard,
                ),
                LooklyPillButton(
                  tapKey: const Key('reminder.card.enable'),
                  label: context.l10n.reminderEnable,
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

/// Profile's "Ertalabki eslatma": the time, or that it is off; a tap opens
/// the times and "O‘chiq". Says why nothing comes when the phone does not
/// allow notifications.
class ReminderSetting extends ConsumerWidget {
  const ReminderSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(reminderControllerProvider);
    final l = context.l10n;
    return Column(
      key: const Key('reminder.setting'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LooklySettingsRow(
          key: const Key('reminder.row'),
          glyph: LucideGlyph.bell,
          label: l.reminderMorning,
          value: !s.loaded
              ? null
              : s.settings.enabled
              ? s.settings.time.label
              : l.reminderOff,
          loading: s.busy,
          onTap: s.loaded && !s.busy ? () => _choose(context, ref) : null,
        ),
        if (s.blocked)
          Padding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.sm, 0, AtlasSpacing.sm, AtlasSpacing.sm),
            child: LooklyNotice(
              key: const Key('reminder.blocked'),
              compact: true,
              message: l.reminderBlocked,
              actions: [
                LooklyNoticeAction(
                  key: const Key('reminder.openSettings'),
                  label: l.weatherOpenSettings,
                  onPressed: ref.read(reminderControllerProvider.notifier).openSettings,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(reminderControllerProvider).settings;
    final off = context.l10n.reminderOff;
    // Null in the record: off (a null answer is a sheet closed without a choice).
    final chosen = await showChoiceSheet<(ReminderTime?,)>(
      context,
      title: context.l10n.reminderMorning,
      choices: [(null,), for (final t in ReminderTime.choices) (t,)],
      current: (settings.enabled ? settings.time : null,),
      label: (c) => c.$1?.label ?? off,
      sheetKey: const Key('reminder.timeSheet'),
      keyOf: (c) => Key('reminder.time.${c.$1?.label ?? 'off'}'),
    );
    // The screen can be gone meanwhile (the session ended while the sheet was open).
    if (chosen == null || !context.mounted) return;
    unawaited(HapticFeedback.selectionClick());
    final c = ref.read(reminderControllerProvider.notifier);
    if (chosen.$1 case final time?) {
      await c.setTime(time);
      await c.setEnabled(true);
    } else {
      await c.setEnabled(false);
    }
  }
}
