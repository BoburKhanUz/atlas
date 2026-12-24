import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../subscription/premium_offer_button.dart';
import '../subscription/providers.dart';
import 'lookly_pill_button.dart';
import 'lucide_icon.dart';

/// Centred message used by empty, error and offline states, in the approved
/// screens' style: a Lucide icon on a soft circle, the title in bold ink, the
/// line under it in grey, the violet pill. Given a height, it fills it and
/// scrolls inside it, so it never overflows on small screens or with large
/// text and pull-to-refresh works on it; inside a page that scrolls as a
/// whole (no height given), it takes its own height, at least the minimum
/// it is given, so the page scrolls it clear of the tab bar. The background
/// stays the page's (the violet haze).
class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.glyph,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    this.message,
    this.action,
  });

  final LucideGlyph glyph;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.hasBoundedHeight;
        final content = ConstrainedBox(
          constraints: BoxConstraints(minHeight: bounded ? constraints.maxHeight : constraints.minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.xl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox.square(
                  dimension: 88,
                  child: DecoratedBox(
                    key: const Key('state.icon'),
                    decoration: BoxDecoration(color: iconBackground, shape: BoxShape.circle),
                    child: Center(child: LucideIcon(glyph, size: 40, color: iconColor)),
                  ),
                ),
                const SizedBox(height: AtlasSpacing.lg),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: AtlasSpacing.xs),
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: AtlasSpacing.lg),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: action),
                ],
              ],
            ),
          ),
        );
        if (!bounded) return content;
        return SingleChildScrollView(physics: const AlwaysScrollableScrollPhysics(), child: content);
      },
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.glyph,
    required this.title,
    this.message,
    this.actionLabel,
    this.actionGlyph,
    this.onAction,
  });

  final LucideGlyph glyph;
  final String title;
  final String? message;
  final String? actionLabel;
  final LucideGlyph? actionGlyph;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => _MessageView(
    glyph: glyph,
    iconColor: context.palette.accentVivid,
    iconBackground: context.palette.accentSoft,
    title: title,
    message: message,
    action: actionLabel != null && onAction != null
        ? LooklyPillButton(label: actionLabel!, glyph: actionGlyph, expand: true, onPressed: onAction)
        : null,
  );
}

/// A section refused because it is Premium-only (B11, [ApiFailure.needsPremium]):
/// the message, and "Premium’ni ko‘rish" (the paywall) while the owner's
/// payments switch is on and the user is free. Never a retry (it cannot
/// help) nor a website payment link (store rules); with payments off it
/// shows the message alone, as before B11.
class PremiumStateView extends ConsumerWidget {
  const PremiumStateView({super.key = const Key('premiumRequired'), required this.message});

  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    liveRegion: true,
    child: _MessageView(
      glyph: LucideGlyph.gem,
      iconColor: context.palette.accentVivid,
      iconBackground: context.palette.accentSoft,
      title: context.l10n.premiumStateTitle,
      message: message,
      action: ref.watch(premiumOfferProvider) ? const PremiumOfferButton() : null,
    ),
  );
}

/// User-facing error. [message] must already be a friendly text — never a
/// raw exception or backend error string.
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({super.key, this.title, this.message, this.onRetry, this.retrying = false});

  /// Default: "Nimadir xato ketdi".
  final String? title;

  /// Default: "Qayta urinib ko‘ring…".
  final String? message;
  final VoidCallback? onRetry;
  final bool retrying;

  @override
  Widget build(BuildContext context) => _MessageView(
    glyph: LucideGlyph.circleAlert,
    iconColor: context.palette.error,
    iconBackground: context.palette.errorSoft,
    title: title ?? context.l10n.errorTitle,
    message: message ?? context.l10n.errorMessage,
    action: onRetry == null
        ? null
        : LooklyPillButton(
            label: context.l10n.commonRetry,
            glyph: LucideGlyph.refresh,
            expand: true,
            loading: retrying,
            onPressed: onRetry,
          ),
  );
}

class OfflineStateView extends StatelessWidget {
  const OfflineStateView({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => _MessageView(
    glyph: LucideGlyph.wifiOff,
    iconColor: context.palette.warning,
    iconBackground: context.palette.warningSoft,
    title: context.l10n.offlineTitle,
    message: context.l10n.offlineMessage,
    action: onRetry == null
        ? null
        : LooklyPillButton(
            label: context.l10n.commonRetry,
            glyph: LucideGlyph.refresh,
            expand: true,
            onPressed: onRetry,
          ),
  );
}

/// Shown above content that is still on screen when a refresh failed: the
/// old data stays, and this says it may be out of date, with a retry.
/// [message] must already be a friendly text (e.g. `ApiFailure.userMessage`).
class RefreshFailedBanner extends StatelessWidget {
  const RefreshFailedBanner({super.key = const Key('refreshFailed'), required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: AtlasSpacing.md),
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.md, AtlasSpacing.md, AtlasSpacing.sm),
        decoration: BoxDecoration(color: context.palette.errorSoft, borderRadius: AtlasRadii.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LucideIcon(LucideGlyph.circleAlert, size: 22, color: context.palette.error),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Text(
                    context.l10n.staleRefreshFailed(message),
                    style: text.bodyMedium?.copyWith(color: context.palette.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AtlasSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: LooklyPillButton(
                key: const Key('refreshFailed.retry'),
                label: context.l10n.commonRetry,
                glyph: LucideGlyph.refresh,
                filled: false,
                onPressed: onRetry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
