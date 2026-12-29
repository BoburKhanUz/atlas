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
                    Expanded(child: Text(context.l10n.reminderMorning, style: rowLabel)),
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
                label: context.l10n.reminderTimeLabel(s.settings.time.label),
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
                        Expanded(child: Text(context.l10n.reminderTime, style: rowLabel)),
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
                  message: context.l10n.reminderBlocked,
                  actions: [
                    LooklyNoticeAction(
                      key: const Key('reminder.openSettings'),
                      label: context.l10n.weatherOpenSettings,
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
    final chosen = await showChoiceSheet(
      context,
      title: context.l10n.reminderTimeTitle,
      choices: ReminderTime.choices,
      current: current,
      label: (t) => t.label,
      sheetKey: const Key('reminder.timeSheet'),
      keyOf: (t) => Key('reminder.time.${t.label}'),
    );
    // The screen can be gone meanwhile (the session ended while the sheet was open).
    if (chosen != null && context.mounted) await ref.read(reminderControllerProvider.notifier).setTime(chosen);
  }
}
