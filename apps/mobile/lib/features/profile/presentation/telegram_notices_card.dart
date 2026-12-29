import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/session/providers.dart';
import '../../../core/weather/data/cities.dart';
import '../../../core/weather/presentation/weather_card.dart' show pickCity;
import '../../../core/weather/providers.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../domain/telegram_link.dart';
import '../providers.dart';

extension on TelegramNotice {
  LucideGlyph get glyph => switch (this) {
    TelegramNotice.newSignIn => LucideGlyph.shieldCheck,
    TelegramNotice.premium => LucideGlyph.gem,
    TelegramNotice.garmentAnalysis => LucideGlyph.shirt,
    TelegramNotice.morningOutfit => LucideGlyph.sparkles,
  };

  String label(AppLocalizations l) => switch (this) {
    TelegramNotice.newSignIn => l.telegramNoticeNewSignIn,
    TelegramNotice.premium => l.telegramNoticePremium,
    TelegramNotice.garmentAnalysis => l.telegramNoticeGarments,
    TelegramNotice.morningOutfit => l.telegramNoticeMorning,
  };

  String line(AppLocalizations l) => switch (this) {
    TelegramNotice.newSignIn => l.telegramNoticeNewSignInLine,
    TelegramNotice.premium => l.telegramNoticePremiumLine,
    TelegramNotice.garmentAnalysis => l.telegramNoticeGarmentsLine,
    TelegramNotice.morningOutfit => l.telegramNoticeMorningLine,
  };
}

/// What the bot would send, before an account is linked.
class TelegramOffers extends StatelessWidget {
  const TelegramOffers(this.offered, {super.key});
  final Set<TelegramNotice> offered;

  @override
  Widget build(BuildContext context) => _Titled(
    title: context.l10n.telegramLinkGets,
    children: [
      for (final n in TelegramNotice.values)
        if (offered.contains(n)) _NoticeRow(n, key: Key('telegram.offer.${n.name}')),
    ],
  );
}

/// The switches of what the bot sends to the linked account, and the morning
/// outfit's time and city. A choice shows at once; when the server did not
/// take it, the switch goes back and a message says why.
class TelegramNoticesCard extends ConsumerWidget {
  const TelegramNoticesCard({super.key, required this.offered, required this.settings, required this.enabled});

  final Set<TelegramNotice> offered;
  final TelegramNoticeSettings settings;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;

    Future<void> change(TelegramNoticeSettings Function(TelegramNoticeSettings now) to) async {
      final messenger = ScaffoldMessenger.of(context);
      final link = ref.read(telegramLinkProvider.notifier);
      // As they are now: another switch may have been turned meanwhile.
      final now = ref.read(telegramLinkProvider).settings;
      if (now == null) return;
      final error = await link.change(to(now));
      if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
    }

    Future<void> turn(TelegramNotice notice, bool on) async {
      unawaited(HapticFeedback.selectionClick());
      String? city;
      if (notice == TelegramNotice.morningOutfit && on && settings.morningCity == null) {
        // The city of the app's weather; without one, it is asked for.
        final user = ref.read(authStateProvider).user?.id;
        if (user == null) return;
        city = (await ref.read(cityStoreProvider).read(user))?.id;
        if (!context.mounted) return;
        city ??= (await pickCity(context))?.id;
        if (city == null || !context.mounted) return;
      }
      await change((s) => s.turned(notice, on: on).morning(city: city));
    }

    Future<void> chooseTime() async {
      final time = await showChoiceSheet(
        context,
        title: l.telegramMorningTimeTitle,
        choices: TelegramNoticeSettings.morningTimes,
        current: settings.morningTime,
        label: (t) => t,
        sheetKey: const Key('telegram.timeSheet'),
        keyOf: (t) => Key('telegram.time.$t'),
      );
      if (time != null && time != settings.morningTime && context.mounted) await change((s) => s.morning(time: time));
    }

    Future<void> chooseCity() async {
      final city = await pickCity(context, chosen: settings.morningCity);
      if (city != null && city.id != settings.morningCity && context.mounted) {
        await change((s) => s.morning(city: city.id));
      }
    }

    final morning = settings.isOn(TelegramNotice.morningOutfit);
    return _Titled(
      title: l.telegramNotices,
      children: [
        for (final n in TelegramNotice.values)
          if (offered.contains(n))
            MergeSemantics(
              child: _NoticeRow(
                n,
                trailing: Switch(
                  key: Key('telegram.notice.${n.name}'),
                  value: settings.isOn(n),
                  activeTrackColor: context.palette.accent,
                  onChanged: enabled ? (on) => unawaited(turn(n, on)) : null,
                ),
              ),
            ),
        if (offered.contains(TelegramNotice.morningOutfit)) ...[
          if (morning) ...[
            _ValueRow(
              key: const Key('telegram.morningTime'),
              glyph: LucideGlyph.clock,
              label: l.telegramMorningTime,
              line: l.telegramMorningTimeZone,
              value: settings.morningTime,
              onTap: enabled ? chooseTime : null,
            ),
            _ValueRow(
              key: const Key('telegram.morningCity'),
              glyph: LucideGlyph.mapPin,
              label: l.telegramMorningCity,
              value: Cities.byId(settings.morningCity)?.name ?? '',
              onTap: enabled ? chooseCity : null,
            ),
          ],
          Padding(
            key: const Key('telegram.morningNotes'),
            padding: const EdgeInsets.only(left: 56, bottom: AtlasSpacing.sm),
            child: Text(
              '${l.telegramMorningNeeds}\n${l.telegramMorningCityKept}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.textSecondary),
            ),
          ),
        ],
      ],
    );
  }
}

/// A heading over a white card of rows with a hairline between them.
class _Titled extends StatelessWidget {
  const _Titled({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.xxs, AtlasSpacing.xs, AtlasSpacing.xxs, AtlasSpacing.xs),
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
          ),
        ),
      ),
      LooklyCard(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, row) in children.indexed) ...[
              if (i > 0 && row is! Padding)
                Divider(height: 1, thickness: 1, color: context.palette.hairline, indent: 56),
              row,
            ],
          ],
        ),
      ),
    ],
  );
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow(this.notice, {super.key, this.trailing});
  final TelegramNotice notice;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) =>
      _Row(glyph: notice.glyph, label: notice.label(context.l10n), line: notice.line(context.l10n), trailing: trailing);
}

/// A row that opens a choice; its [value] now is in violet.
class _ValueRow extends StatelessWidget {
  const _ValueRow({
    super.key,
    required this.glyph,
    required this.label,
    required this.value,
    this.line,
    required this.onTap,
  });
  final LucideGlyph glyph;
  final String label;
  final String value;
  final String? line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    value: value,
    hint: line,
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      borderRadius: BorderRadius.circular(AtlasCards.inner),
      onTap: onTap,
      child: _Row(
        glyph: glyph,
        tile: false,
        label: label,
        line: line,
        value: value,
        gap: AtlasSpacing.xxs,
        trailing: LucideIcon(LucideGlyph.chevronRight, color: context.palette.ink),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.glyph,
    required this.label,
    this.line,
    this.value,
    this.trailing,
    this.gap = AtlasSpacing.xs,
    this.tile = true,
  });
  final LucideGlyph glyph;
  final String label;
  final String? line;

  /// At the end of the label's line; under it where the two do not fit.
  final String? value;

  /// Before [trailing].
  final double gap;
  final Widget? trailing;
  final bool tile;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
        child: Row(
          children: [
            Container(
              width: 44,
              height: tile ? 44 : null,
              decoration: tile ? BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)) : null,
              child: Center(child: LucideIcon(glyph, size: 22, color: p.accent)),
            ),
            const SizedBox(width: AtlasSpacing.sm),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AtlasSpacing.xs,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: p.ink),
                      ),
                      if (line case final line?) Text(line, style: text.bodySmall?.copyWith(color: p.textSecondary)),
                    ],
                  ),
                  // A city is one word: a little smaller rather than broken.
                  if (value case final value?)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: p.accent),
                      ),
                    ),
                ],
              ),
            ),
            if (trailing case final trailing?) ...[SizedBox(width: gap), trailing],
          ],
        ),
      ),
    );
  }
}
