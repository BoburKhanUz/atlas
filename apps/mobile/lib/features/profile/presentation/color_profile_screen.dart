import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai_report/domain/ai_report.dart';
import '../../../core/ai_report/presentation/ai_report_action.dart';
import '../../../core/analysis/confidence_rules.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/color_profile.dart';
import '../providers.dart';
import 'color_profile_controller.dart';
import 'profile_labels.dart';

/// The server's current colour profile (the owner's mockup
/// `design/m5-color-profile.png`): the season, the five attributes, the
/// palettes and "Qayta aniqlash"; delete at the top. Before any analysis:
/// the illustration and "Selfi orqali aniqlash". While the owner has the
/// colour analysis switched off (P1.4), the notice says so and a new
/// analysis cannot be started; the profile can still be read and deleted.
class ColorProfileScreen extends ConsumerWidget {
  const ColorProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(colorProfileProvider);
    final c = ref.read(colorProfileProvider.notifier);
    final on = ref.watch(featureSwitchesProvider.select((f) => f.colorProfile));
    ref.listen(colorProfileProvider, (prev, next) {
      final messenger = ScaffoldMessenger.of(context);
      final failure = next.failure;
      if (prev?.deleting == true && !next.deleting && failure == null) {
        final l = context.l10n;
        messenger.showSnackBar(
          SnackBar(content: Text(next.lock == null ? l.colorProfileDeleted : l.colorProfileDeletedLocked)),
        );
      } else if ((next.current != null || next.lock != null) && failure != null && failure != prev?.failure) {
        // A failed delete or refresh keeps the profile on screen and says so.
        messenger.showSnackBar(SnackBar(content: Text(failure.userMessage)));
      }
    });
    void analyse() => context.push(AtlasRoutes.profileColorAnalyze);
    final disabled = LooklyNotice(
      key: const Key('color.disabled'),
      message: UserMessages.featureDisabled,
      liveRegion: true,
    );

    final Widget body = switch (s.current) {
      // Premium-only for this user (B11): no retry; pulled down, it is read
      // again (Premium bought meanwhile). The trash above still deletes it.
      null when s.lock != null => RefreshIndicator(
        onRefresh: c.refresh,
        child: PremiumStateView(message: s.lock!.userMessage),
      ),
      null when s.status == ColorProfileStatus.failed =>
        s.failure is NoNetworkFailure
            ? OfflineStateView(onRetry: c.refresh)
            : ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.refresh),
      null => const LoadingView(items: 2),
      NotAnalysed() => _NotAnalysed(onAnalyse: on ? analyse : null, notice: on ? null : disabled),
      final Analysed a => FadedEdges(
        child: RefreshIndicator(
          onRefresh: c.refresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              AtlasSpacing.screen,
              AtlasSpacing.md,
              AtlasSpacing.screen,
              AtlasSpacing.md + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              ColorProfileView(
                analysed: a,
                // The owner's decision 1: the result can be reported, under
                // the disclaimer.
                footer: ColorProfileReport(profile: a.profile, keyPrefix: 'color'),
              ),
              const SizedBox(height: AtlasSpacing.md),
              if (!on) ...[disabled, const SizedBox(height: AtlasSpacing.sm)],
              LooklyPillButton(
                key: const Key('color.reanalyze'),
                label: context.l10n.colorProfileRedo,
                glyph: LucideGlyph.camera,
                filled: false,
                expand: true,
                onPressed: s.deleting || !on ? null : analyse,
              ),
            ],
          ),
        ),
      ),
    };
    // While the delete is sent the page stays, so its outcome is seen.
    return PopScope(
      canPop: !s.deleting,
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                LooklyTopBar(
                  title: context.l10n.colorProfileTitle,
                  backKey: const Key('color.back'),
                  onBack: s.deleting ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
                  actions: [
                    // A locked profile may be one analysed before (B11).
                    if (s.current is Analysed || s.lock != null)
                      RoundIconButton(
                        key: const Key('color.delete'),
                        glyph: LucideGlyph.trash,
                        label: context.l10n.colorProfileDeleteLabel,
                        color: context.palette.error,
                        loading: s.deleting,
                        onPressed: s.status == ColorProfileStatus.ready ? () => _confirmDelete(context, c) : null,
                      ),
                  ],
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _confirmDelete(BuildContext context, ColorProfileController c) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: context.palette.scrim,
    builder: (_) => LooklyConfirmDialog(
      title: context.l10n.colorProfileDeleteTitle,
      message: context.l10n.colorProfileDeleteMessage,
      confirmLabel: context.l10n.commonDelete,
      confirmKey: const Key('color.confirmDelete'),
      destructive: true,
    ),
  );
  if (ok == true) await c.delete();
}

/// No analysis yet: the illustration, what it is for, and the way to start.
class _NotAnalysed extends StatelessWidget {
  const _NotAnalysed({required this.onAnalyse, this.notice});

  /// Null: disabled (the colour analysis is switched off).
  final VoidCallback? onAnalyse;

  /// Shown above the button: why it is disabled.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      key: const Key('color.notAnalysed'),
      children: [
        Expanded(
          child: FadedEdges(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.md),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 2 * AtlasSpacing.md)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/illustrations/color_profile.webp',
                        key: const Key('color.illustration'),
                        // Smaller on a short phone, so the title stays in view.
                        height: math.min(240, box.maxHeight * 0.4),
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(height: AtlasSpacing.lg),
                      // Shrinks rather than split "aniqlanmagan" on a narrow phone.
                      FittedTitle(
                        context.l10n.colorProfileEmptyTitle,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.palette.ink,
                          fontSize: 30,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.sm),
                      Text(
                        context.l10n.colorProfileEmptyBody,
                        textAlign: TextAlign.center,
                        style: text.bodyLarge?.copyWith(color: context.palette.textSecondary, fontSize: 17),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AtlasSpacing.screen,
            AtlasSpacing.xs,
            AtlasSpacing.screen,
            AtlasSpacing.sm + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (notice case final n?) ...[n, const SizedBox(height: AtlasSpacing.sm)],
              LooklyPillButton(
                key: const Key('color.analyze'),
                label: context.l10n.colorProfileAnalyseSelfie,
                glyph: LucideGlyph.camera,
                expand: true,
                onPressed: onAnalyse,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One colour profile (the server's current one, or an analysis result): a
/// warning when it is unsure, the season, the attributes, the palettes and
/// the server's note.
/// "Shikoyat qilish" on a colour profile result [profile] (the colour
/// profile page and the selfie analysis's result), or "Shikoyat yuborildi"
/// once reported. The mark is kept by the one colour profile state, so both
/// pages show it. Offered only while [profile] is the server's current
/// result as this app knows it: a result replaced or deleted cannot be
/// reported (the server would answer NOT_FOUND).
class ColorProfileReport extends ConsumerWidget {
  const ColorProfileReport({super.key, required this.profile, required this.keyPrefix});
  final ColorProfile profile;
  final String keyPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(colorProfileProvider.select((s) => s.current));
    final ColorProfile shown;
    switch (current) {
      case Analysed(:final profile) when profile.id == this.profile.id && profile.analyzedAt == this.profile.analyzedAt:
        shown = profile;
      case null:
        shown = profile;
      case _:
        return const SizedBox.shrink();
    }
    final c = ref.read(colorProfileProvider.notifier);
    return AiReportAction(
      target: AiReportTarget.colorProfile(shown.id, shown.analyzedAt),
      reported: shown.reported || profile.reported,
      keyPrefix: keyPrefix,
      onSent: () => c.reported(shown.analyzedAt),
      onGone: () => unawaited(c.reportGone()),
    );
  }
}

class ColorProfileView extends StatelessWidget {
  const ColorProfileView({super.key, required this.analysed, this.footer});
  final Analysed analysed;

  /// Under the disclaimer, at its start ("Shikoyat qilish" on the colour
  /// profile page).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = analysed.profile;
    final text = Theme.of(context).textTheme;
    final confidence = p.confidence;
    final low = confidence != null && ConfidenceRules.levelOf(confidence) == ConfidenceLevel.low;
    final d = p.analyzedAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final date = '${two(d.day)}.${two(d.month)}.${d.year}';
    return Column(
      key: const Key('color.analysed'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (low) ...[
          LooklyNotice(key: const Key('color.lowConfidence'), message: context.l10n.colorProfileLowConfidence),
          const SizedBox(height: AtlasSpacing.md),
        ],
        _SeasonCard(season: p.season, secondary: p.secondarySeason, colors: p.recommendedColors),
        const SizedBox(height: AtlasSpacing.md),
        LooklyCard(
          padding: const EdgeInsets.fromLTRB(20, AtlasSpacing.xs, 20, AtlasSpacing.xs),
          child: Column(
            children: [
              for (final (i, (key, glyph, label, value)) in [
                ('tone', LucideGlyph.thermometer, context.l10n.colorProfileTone, ProfileLabels.undertone(p.undertone)),
                (
                  'contrast',
                  LucideGlyph.contrast,
                  context.l10n.colorProfileContrast,
                  ProfileLabels.contrast(p.contrastLevel),
                ),
                ('skin', LucideGlyph.layers, context.l10n.colorProfileSkin, ProfileLabels.skinTone(p.skinTone)),
                ('hair', LucideGlyph.wind, context.l10n.colorProfileHair, ProfileLabels.color(p.hairColor)),
                ('eyes', LucideGlyph.eye, context.l10n.colorProfileEyes, ProfileLabels.color(p.eyeColor)),
              ].indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: context.palette.hairline),
                _Attribute(key: Key('color.attr.$key'), glyph: glyph, label: label, value: value),
              ],
            ],
          ),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Text(
          confidence == null
              ? context.l10n.colorProfileAnalysed(date)
              : context.l10n.colorProfileAnalysedConfidence(date, (confidence * 100).round()),
          key: const Key('color.date'),
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
        ),
        for (final (key, glyph, title, colors) in [
          ('color.recommended', LucideGlyph.sparkles, context.l10n.colorProfileRecommended, p.recommendedColors),
          ('color.neutral', LucideGlyph.layers, context.l10n.colorProfileNeutral, p.neutralColors),
          ('color.caution', LucideGlyph.triangleAlert, context.l10n.colorProfileCaution, p.cautionColors),
        ])
          if (colors.isNotEmpty) ...[
            const SizedBox(height: AtlasSpacing.md),
            _Palette(key: Key(key), glyph: glyph, title: title, colors: colors),
          ],
        const SizedBox(height: AtlasSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: LucideIcon(LucideGlyph.info, size: 20, color: context.palette.accent),
            ),
            const SizedBox(width: AtlasSpacing.xs),
            Expanded(
              child: Text(
                analysed.disclaimer,
                key: const Key('color.disclaimer'),
                style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
              ),
            ),
          ],
        ),
        if (footer case final f?)
          Padding(
            padding: const EdgeInsets.only(top: AtlasSpacing.xxs),
            child: Align(alignment: AlignmentDirectional.centerStart, child: f),
          ),
      ],
    );
  }
}

/// "Sizning mavsumingiz", the season large beside the first recommended
/// colours, and the close alternative (or why there is no season).
class _SeasonCard extends StatelessWidget {
  const _SeasonCard({required this.season, required this.secondary, required this.colors});
  final String? season;
  final String? secondary;
  final List<String> colors;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dots = [for (final c in colors.take(4)) ?ProfileLabels.option(c)?.swatch];
    final name = season == null ? context.l10n.colorProfileSeasonUnknown : ProfileLabels.season(season);
    return LooklyCard(
      padding: const EdgeInsets.all(20),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.colorProfileYourSeason,
              style: text.bodyLarge?.copyWith(color: context.palette.textSecondary, fontSize: 17),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      name,
                      key: const Key('color.season'),
                      maxLines: 1,
                      style: text.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: context.palette.ink,
                        fontSize: season == null ? 34 : 48,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
                if (dots.isNotEmpty) ...[const SizedBox(width: AtlasSpacing.md), _Dots(colors: dots)],
              ],
            ),
            if (season == null) ...[
              const SizedBox(height: AtlasSpacing.xs),
              Text(
                context.l10n.colorProfileSeasonUnsure,
                key: const Key('color.noSeason'),
                style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
              ),
            ] else if (secondary != null) ...[
              const SizedBox(height: AtlasSpacing.sm),
              DecoratedBox(
                // A pill on one line; a rounded box when large text wraps it.
                decoration: BoxDecoration(color: context.palette.lilac, borderRadius: AtlasRadii.card),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: AtlasSpacing.xs),
                  child: Text(
                    context.l10n.colorProfileCloseSeason(ProfileLabels.season(secondary)),
                    key: const Key('color.secondary'),
                    style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The first recommended colours as overlapping circles (decorative: the
/// palette below names them).
class _Dots extends StatelessWidget {
  const _Dots({required this.colors});
  final List<Color> colors;

  static const _size = 40.0;
  static const _step = 28.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: _size + _step * (colors.length - 1),
        height: _size,
        child: Stack(
          children: [
            for (final (i, c) in colors.indexed)
              Positioned(
                left: _step * i,
                child: Container(
                  width: _size,
                  height: _size,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.palette.surface, width: 2),
                    // A thin outer ring, so a white or cream dot shows on the white card.
                    boxShadow: [BoxShadow(color: context.palette.swatchRing, spreadRadius: 1)],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One attribute row: an icon, the label in grey, the value in bold at the
/// right (read as "Ton: Iliq").
class _Attribute extends StatelessWidget {
  const _Attribute({super.key, required this.glyph, required this.label, required this.value});
  final LucideGlyph glyph;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            LucideIcon(glyph, size: 24, color: context.palette.accent),
            const SizedBox(width: AtlasSpacing.sm),
            // The value at the right; under the label when large text leaves no room.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AtlasSpacing.sm,
                children: [
                  Text(label, style: text.bodyLarge?.copyWith(color: context.palette.textSecondary, fontSize: 17)),
                  Text(
                    value,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink,
                      fontSize: 17,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A palette card: its icon and title, then each colour as a circle with
/// its name under it, as many to a row as fit with every word whole.
class _Palette extends StatelessWidget {
  const _Palette({super.key, required this.glyph, required this.title, required this.colors});
  final LucideGlyph glyph;
  final String title;
  final List<String> colors;

  static const _gap = AtlasSpacing.xs;
  static const _circle = 48.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final labelStyle = text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: context.palette.ink, fontSize: 13);
    final scaler = MediaQuery.textScalerOf(context);
    return LooklyCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LucideIcon(glyph, size: 26, color: context.palette.accent),
              const SizedBox(width: AtlasSpacing.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink,
                      fontSize: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AtlasSpacing.md),
          LayoutBuilder(
            builder: (context, box) {
              var word = _circle + 4;
              for (final c in colors) {
                for (final w in ProfileLabels.color(c).split(' ')) {
                  final painter = TextPainter(
                    text: TextSpan(text: w, style: labelStyle),
                    textDirection: TextDirection.ltr,
                    textScaler: scaler,
                    maxLines: 1,
                  )..layout();
                  word = math.max(word, painter.width + 1);
                  painter.dispose();
                }
              }
              final fit = ((box.maxWidth + _gap) / (word + _gap)).floor();
              final columns = fit.clamp(1, math.min(5, colors.length));
              final cell = (box.maxWidth - _gap * (columns - 1)) / columns;
              return Wrap(
                spacing: _gap,
                runSpacing: AtlasSpacing.sm,
                children: [
                  for (final c in colors)
                    SizedBox(
                      width: cell,
                      child: Column(
                        children: [
                          ExcludeSemantics(
                            child: Container(
                              width: _circle,
                              height: _circle,
                              decoration: BoxDecoration(
                                color: ProfileLabels.option(c)?.swatch ?? context.palette.skeleton,
                                shape: BoxShape.circle,
                                border: Border.all(color: context.palette.swatchRing),
                              ),
                            ),
                          ),
                          const SizedBox(height: AtlasSpacing.xs),
                          Text(ProfileLabels.color(c), textAlign: TextAlign.center, maxLines: 2, style: labelStyle),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
