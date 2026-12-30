import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'today_worn_controller.dart';

/// "Bugun kiydim": puts the outfit on today as worn (replacing another
/// outfit planned for today); "Bugun kiyildi" when it is, and a tap takes
/// the mark back (the outfit stays planned for today). Only a saved outfit
/// goes on the calendar: [save] saves it first when it is not one.
class WearTodayButton extends ConsumerStatefulWidget {
  const WearTodayButton({super.key, required this.outfitId, required this.save, this.disabled = false});

  /// The saved outfit's id; null while it is not saved.
  final String? outfitId;

  /// Saves the outfit and gives its id; null when that failed (told by the
  /// screen that owns the outfit).
  final Future<String?> Function() save;

  /// Another change of the outfit is being sent.
  final bool disabled;

  @override
  ConsumerState<WearTodayButton> createState() => _WearTodayButtonState();
}

class _WearTodayButtonState extends ConsumerState<WearTodayButton> {
  bool _saving = false;

  Future<void> _tap() async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final l = context.l10n;
    var id = widget.outfitId;
    if (id == null) {
      setState(() => _saving = true);
      id = await widget.save();
      if (!mounted) return;
      setState(() => _saving = false);
      if (id == null) return;
    }
    // Held while the request runs: the button may not watch it yet.
    final held = ref.listenManual(todayWornProvider(id), (_, _) {});
    try {
      final c = ref.read(todayWornProvider(id).notifier);
      final worn = c.wornToday;
      final failure = await c.toggle();
      if (failure == null) {
        unawaited(HapticFeedback.mediumImpact());
        messenger.showSnackBar(SnackBar(content: Text(worn ? l.outfitMarkRemoved : l.outfitMarkedWorn)));
        return;
      }
      // Premium-only (B11): the paywall while payments are on.
      final offer = failure.needsPremium && mounted && ref.read(premiumOfferProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(failure.userMessage),
          action: offer
              ? SnackBarAction(
                  key: const Key('outfit.wearToday.premium'),
                  label: l.premiumSeeOffer,
                  onPressed: () => router.push(AtlasRoutes.premium),
                )
              : null,
        ),
      );
    } finally {
      held.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.outfitId;
    final s = id == null ? const TodayWornState() : ref.watch(todayWornProvider(id));
    final worn = id != null && ref.read(todayWornProvider(id).notifier).wornToday;
    final busy = _saving || s.busy;
    final label = worn ? context.l10n.outfitWornToday : context.l10n.outfitWearToday;
    return PillWholeWords(
      label: label,
      child: LooklyPillButton(
        key: const Key('outfit.wearToday'),
        label: label,
        semanticLabel: worn ? context.l10n.outfitWornTodayRemove : null,
        glyph: LucideGlyph.check,
        filled: !worn,
        selected: worn,
        expand: true,
        loading: busy,
        onPressed: widget.disabled || busy || s.locked ? null : _tap,
      ),
    );
  }
}
