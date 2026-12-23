import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../optional_update_offer.dart';
import '../providers.dart';
import '../store_link.dart';

/// How the optional update sheet was closed.
enum _Choice { updated, later }

/// Offers the released version once the main tabs show
/// (docs/plan/P0-app-policy.md, decision 4): a sheet with "Yangilash" and
/// "Keyinroq". It never blocks: the user closing it any way but "Yangilash"
/// counts as "Keyinroq", which hides that version for 3 days. Nothing is offered when
/// there is no store link to send the user to, nor while another screen
/// covers the tabs: the update and maintenance screens come first. When the
/// app leaves the tabs for one of them, the sheet goes with the tabs and the
/// version is offered again on the way back, not put off.
class OptionalUpdatePrompt extends ConsumerStatefulWidget {
  const OptionalUpdatePrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OptionalUpdatePrompt> createState() => _OptionalUpdatePromptState();
}

class _OptionalUpdatePromptState extends ConsumerState<OptionalUpdatePrompt> {
  OptionalUpdateOffer? _offer;
  ModalRoute<Object?>? _route;
  bool _showing = false;

  /// Whether the tabs are what the user sees: false while a screen replaces
  /// them (the router going to the update or maintenance screen) or covers
  /// them.
  bool get _onTop => _route?.isCurrent ?? true;

  void _watch(OptionalUpdateOffer offer) {
    if (identical(offer, _offer)) return;
    _offer?.removeListener(_changed);
    _offer = offer..addListener(_changed);
    _changed();
  }

  void _changed() {
    if (_showing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    // A post-frame callback schedules no frame: an offer that is ready while
    // the screen is still must not wait for something else to redraw.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _show() async {
    final offer = _offer;
    if (!mounted || _showing || offer == null || !_onTop) return;
    final version = offer.offeredVersion;
    final gate = ref.read(appUpdateGateProvider);
    final link = storeLinkFor(Theme.of(context).platform, server: gate.serverStoreLink);
    if (version == null || link == null) return;
    _showing = true;
    final choice = await showModalBottomSheet<_Choice>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: context.palette.surface,
      barrierColor: context.palette.scrim,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      isScrollControlled: true,
      builder: (_) => OptionalUpdateSheet(
        currentVersion: gate.currentVersion,
        version: version,
        notes: gate.releaseNotes,
        link: link,
      ),
    );
    _showing = false;
    // The sheet went with the tabs (the router left them): not the user's
    // choice, so nothing is put off.
    if (!mounted || (choice == null && !_onTop)) return;
    if (choice == _Choice.updated) {
      offer.handled();
    } else {
      await offer.later();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also called when the tabs become current again: offer what waits.
    _route = ModalRoute.of(context);
    if (_offer != null) _changed();
  }

  @override
  void dispose() {
    _offer?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _watch(ref.watch(optionalUpdateOfferProvider));
    return widget.child;
  }
}

/// The sheet's content: the new version, its notes, "Yangilash" (opens the
/// store) and "Keyinroq".
class OptionalUpdateSheet extends ConsumerStatefulWidget {
  const OptionalUpdateSheet({
    super.key,
    required this.currentVersion,
    required this.version,
    required this.notes,
    required this.link,
  });

  final String? currentVersion;
  final String version;
  final String? notes;
  final Uri link;

  @override
  ConsumerState<OptionalUpdateSheet> createState() => _OptionalUpdateSheetState();
}

class _OptionalUpdateSheetState extends ConsumerState<OptionalUpdateSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _update() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var opened = false;
    try {
      opened = await ref.read(linkLauncherProvider)(widget.link);
      if (!opened) AppLog.warn('the store page did not open (no app took the link)');
    } on Object catch (error) {
      // Logged by type only: the message may name the device's apps.
      AppLog.warn('the store page did not open (${error.runtimeType})');
    }
    if (!mounted) return;
    if (opened) {
      Navigator.pop(context, _Choice.updated);
      return;
    }
    final store = Theme.of(context).platform == TargetPlatform.iOS ? 'App Store' : 'Google Play';
    setState(() {
      _busy = false;
      _error = context.l10n.updateStoreFailed(store);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final current = widget.currentVersion;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SizedBox.square(
                dimension: 64,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: context.palette.accentSoft, shape: BoxShape.circle),
                  child: Center(child: LucideIcon(LucideGlyph.smartphone, size: 28, color: context.palette.accent)),
                ),
              ),
            ),
            const SizedBox(height: AtlasSpacing.md),
            Semantics(
              header: true,
              child: Text(
                context.l10n.updateReady,
                key: const Key('update.offer.title'),
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: context.palette.ink,
                  fontSize: 22,
                ),
              ),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            Text(
              current == null
                  ? context.l10n.updateVersion(widget.version)
                  : context.l10n.updateVersionTo(current, widget.version),
              key: const Key('update.offer.version'),
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            Text(
              widget.notes ?? context.l10n.updateNotes,
              key: const Key('update.offer.notes'),
              textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(color: context.palette.ink),
            ),
            const SizedBox(height: AtlasSpacing.lg),
            if (_error != null) ...[
              AuthNotice(key: const Key('update.offer.error'), message: _error!),
              const SizedBox(height: AtlasSpacing.sm),
            ],
            LooklyPillButton(
              key: const Key('update.offer.update'),
              label: context.l10n.updateButton,
              expand: true,
              loading: _busy,
              onPressed: _update,
            ),
            const SizedBox(height: AtlasSpacing.xs),
            LooklyPillButton(
              key: const Key('update.offer.later'),
              label: context.l10n.reminderLater,
              filled: false,
              expand: true,
              onPressed: _busy ? null : () => Navigator.pop(context, _Choice.later),
            ),
          ],
        ),
      ),
    );
  }
}
