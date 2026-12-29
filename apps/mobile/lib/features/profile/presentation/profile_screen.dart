import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/format/uz_phone.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/language/app_language.dart';
import '../../../core/language/providers.dart';
import '../../../core/legal/legal_document_kind.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/profile/options.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_header_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/color_profile.dart';
import '../domain/profile_counts.dart';
import '../providers.dart';
import 'color_profile_controller.dart';
import 'profile_controller.dart';
import 'profile_labels.dart';
import 'theme_setting.dart';

/// The Profile tab (the owner's mockup `design/m5-profile.png`): who you are,
/// what you have in Lookly, how complete the profile is, your colour profile
/// and preferences, the documents and the account.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.counts, required this.refreshCounts, this.reminder, this.premium});

  /// What the user has in the other tabs (the app reads their lists: Profile
  /// imports no other feature).
  final ProfileCounts counts;

  /// Loads those lists again (pull to refresh).
  final Future<void> Function() refreshCounts;

  /// The morning reminder's setting (the app layer owns the reminder); it
  /// brings its own gap below it.
  final Widget? reminder;

  /// The user's Premium (B11; the app layer gives the Premium feature's
  /// entry); it brings its own gap below it, and shows nothing while the
  /// payments switch is off.
  final Widget? premium;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(profileProvider);
    final auth = ref.watch(authStateProvider);
    final p = s.profile;
    final colorOn = ref.watch(featureSwitchesProvider.select((f) => f.colorProfile));
    final details = [
      p?.name?.trim().isNotEmpty ?? false,
      p?.birthDate != null,
      p?.preferredStyles.isNotEmpty ?? false,
      p?.favoriteColors.isNotEmpty ?? false,
    ];
    final smsOn = ref.watch(featureSwitchesProvider.select((f) => f.smsSignIn));
    final language = ref.watch(appLanguageProvider).nameIn(context.l10n);
    void edit() => context.push(AtlasRoutes.profileEdit);
    Widget boxed(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
      sliver: SliverToBoxAdapter(child: child),
    );

    return AtlasPage(
      title: context.l10n.profileTitle,
      backdrop: context.palette.homeBackdrop,
      header: LooklyHeaderCard(title: context.l10n.profileTitle),
      // The numbers come from the other tabs' lists: a pull refreshes them
      // too, so one that failed is tried again.
      onRefresh: () async {
        await Future.wait([
          ref.read(profileProvider.notifier).refresh(),
          ref.read(colorProfileProvider.notifier).refresh(),
          refreshCounts(),
          // A purchase on another phone, or the owner's switch.
          ref.read(subscriptionProvider.notifier).refresh(),
        ]);
      },
      slivers: [
        if (s.status == ProfileStatus.loading)
          boxed(const SizedBox(height: 420, child: LoadingView(items: 2)))
        else if (p == null)
          // The page scrolls the state as a whole, centred in at least 420.
          boxed(
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 420),
              child: s.failure is NoNetworkFailure
                  ? OfflineStateView(onRetry: ref.read(profileProvider.notifier).refresh)
                  : ErrorStateView(
                      message: s.failure?.userMessage ?? context.l10n.commonLoadFailed,
                      onRetry: ref.read(profileProvider.notifier).refresh,
                    ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
            sliver: SliverList.list(
              children: [
                if (s.failure case final failure?)
                  RefreshFailedBanner(
                    message: failure.userMessage,
                    onRetry: ref.read(profileProvider.notifier).refresh,
                  ),
                _ProfileHeader(
                  name: p.name,
                  email: p.email,
                  phone: p.phone,
                  since: p.createdAt,
                  onTap: auth is LoggingOut ? null : edit,
                ),
                const SizedBox(height: AtlasCards.gap),
                _Stats(counts),
                const SizedBox(height: AtlasCards.gap),
                ?premium,
                LooklyCard(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  child: LooklySettingsRow(
                    key: const Key('profile.wardrobeStats'),
                    glyph: LucideGlyph.chartColumn,
                    label: context.l10n.profileWardrobeStats,
                    onTap: () => context.push(AtlasRoutes.profileStats),
                  ),
                ),
                const SizedBox(height: AtlasCards.gap),
                ?reminder,
                // The app's look (M4): the phone's, light or dark.
                const ThemeSetting(),
                // The colour profile counts only while it is switched on. It is then
                // shown once known, so a complete profile never flashes "4 / 5"
                // while it loads.
                if (!colorOn)
                  _Completion(hint: context.l10n.profileCompletionHintNoColor, steps: details)
                else if (ref.watch(colorProfileProvider.select((c) => c.current)) case final colour?)
                  _Completion(hint: context.l10n.profileCompletionHint, steps: [...details, colour is Analysed]),
                const _ColorProfileCard(),
                const SizedBox(height: AtlasCards.gap),
                _Preferences(
                  title: context.l10n.profileStyles,
                  liked: [
                    for (final o in StyleOption.values)
                      if (p.preferredStyles.contains(o)) o.label,
                  ],
                  disliked: [
                    for (final o in StyleOption.values)
                      if (p.dislikedStyles.contains(o)) o.label,
                  ],
                  onEdit: edit,
                ),
                const SizedBox(height: AtlasCards.gap),
                _Preferences(
                  title: context.l10n.profileColors,
                  liked: [
                    for (final o in ColorOption.values)
                      if (p.favoriteColors.contains(o)) o.label,
                  ],
                  disliked: [
                    for (final o in ColorOption.values)
                      if (p.dislikedColors.contains(o)) o.label,
                  ],
                  swatches: {for (final o in ColorOption.values) o.label: o.swatch},
                  onEdit: edit,
                ),
                const SizedBox(height: AtlasSpacing.md),
                LooklyPillButton(
                  tapKey: const Key('profile.edit'),
                  label: context.l10n.profileEditPreferences,
                  glyph: LucideGlyph.pencil,
                  expand: true,
                  onPressed: edit,
                ),
                const SizedBox(height: AtlasSpacing.md),
                // The number of an e-mail account (a phone-only account has
                // it on the card above); without one, linking it while the
                // owner's SMS switch is on.
                if (p.phone case final phone? when p.email != null) ...[
                  _LinkedPhoneCard(phone),
                  const SizedBox(height: AtlasCards.gap),
                ],
                // The account's sign-in: linking a number, and changing the
                // password of an account with an e-mail (every such account
                // has one; a phone-only account has none to change, B9).
                if ((p.phone == null && smsOn) || p.email != null) ...[
                  LooklyCard(
                    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                    child: Column(
                      children: [
                        if (p.phone == null && smsOn)
                          LooklySettingsRow(
                            key: const Key('profile.linkPhone'),
                            glyph: LucideGlyph.smartphone,
                            label: context.l10n.profileLinkPhone,
                            onTap: auth is LoggingOut ? null : () => context.push(AtlasRoutes.profilePhone),
                          ),
                        if (p.email != null)
                          LooklySettingsRow(
                            key: const Key('profile.password'),
                            glyph: LucideGlyph.lock,
                            label: context.l10n.profileChangePassword,
                            divider: p.phone == null && smsOn,
                            onTap: auth is LoggingOut ? null : () => context.push(AtlasRoutes.profilePassword),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AtlasCards.gap),
                ],
                LooklyCard(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  child: LooklySettingsRow(
                    key: const Key('profile.language'),
                    glyph: LucideGlyph.languages,
                    label: context.l10n.languageSettingsTitle,
                    value: language,
                    onTap: () => context.push(AtlasRoutes.profileLanguage),
                  ),
                ),
                const SizedBox(height: AtlasCards.gap),
                LooklyCard(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  child: Column(
                    children: [
                      LooklySettingsRow(
                        key: const Key('profile.about'),
                        glyph: LucideGlyph.info,
                        label: context.l10n.profileAbout,
                        onTap: () => context.push(AtlasRoutes.profileAbout),
                      ),
                      // The same order as on About (owner, 2026-12-03).
                      for (final kind in const [LegalDocumentKind.terms, LegalDocumentKind.privacy])
                        LooklySettingsRow(
                          key: Key('profile.${kind.name}'),
                          glyph: kind == LegalDocumentKind.privacy ? LucideGlyph.shield : LucideGlyph.fileText,
                          label: kind.label,
                          divider: true,
                          onTap: () => context.push(AtlasRoutes.legal(kind)),
                        ),
                      LooklySettingsRow(
                        key: const Key('profile.consents'),
                        glyph: LucideGlyph.shieldCheck,
                        label: context.l10n.consentsTitle,
                        divider: true,
                        onTap: () => context.push(AtlasRoutes.profileConsents),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AtlasCards.gap),
                LooklyCard(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  child: LooklySettingsRow(
                    key: const Key('profile.logout'),
                    glyph: LucideGlyph.logOut,
                    label: context.l10n.profileSignOut,
                    loading: auth is LoggingOut,
                    onTap: auth is LoggingOut ? null : () => ref.read(sessionControllerProvider).logout(),
                  ),
                ),
                const SizedBox(height: AtlasSpacing.xs),
                _DeleteAccountRow(onTap: auth is LoggingOut ? null : () => context.push(AtlasRoutes.profileDelete)),
                // Room for the floating tab bar under the last row.
                const SizedBox(height: AtlasSpacing.xl),
              ],
            ),
          ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.name,
    required this.email,
    required this.phone,
    required this.since,
    required this.onTap,
  });
  final String? name;

  /// The e-mail is shown when there is one; an account made by phone shows
  /// its number instead.
  final String? email;
  final String? phone;
  final DateTime? since;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final trimmed = name?.trim();
    final hasName = trimmed != null && trimmed.isNotEmpty;
    final contactStyle = text.bodyLarge?.copyWith(
      color: context.palette.onAccent,
      fontWeight: FontWeight.w500,
      fontSize: 16,
    );
    return Material(
      key: const Key('profile.card'),
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: context.palette.violetCard,
          borderRadius: BorderRadius.circular(AtlasCards.radius),
          boxShadow: context.shadows.glow,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AtlasCards.radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AtlasSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: context.palette.surface, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: hasName
                      ? Text(
                          trimmed.characters.first.toUpperCase(),
                          style: text.headlineMedium?.copyWith(
                            color: context.palette.accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 30,
                          ),
                        )
                      : LucideIcon(LucideGlyph.userRound, size: 30, color: context.palette.accent),
                ),
                const SizedBox(width: AtlasSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A long name shrinks to keep each word whole, never "Karimo / va".
                      FittedTitle(
                        hasName ? trimmed : context.l10n.profileEnterName,
                        key: const Key('profile.name'),
                        header: false,
                        style: text.headlineSmall?.copyWith(
                          color: context.palette.onAccent,
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                        ),
                      ),
                      const SizedBox(height: 2),
                      // An address has no spaces: it may wrap after "@" and each "." (an
                      // invisible break there), never shrink or be cut.
                      if (email case final email?)
                        Text(
                          email.replaceAllMapped(RegExp('[@.]'), (m) => '${m[0]}\u200B'),
                          key: const Key('profile.email'),
                          semanticsLabel: email,
                          style: contactStyle,
                        )
                      else if (phone case final phone?)
                        Text(formatUzPhone(phone), key: const Key('profile.phone'), style: contactStyle),
                      if (since != null) ...[
                        const SizedBox(height: AtlasSpacing.xxs),
                        Text(
                          context.l10n.profileWithLookly(sinceMonth(since!.toLocal())),
                          key: const Key('profile.since'),
                          style: text.bodySmall?.copyWith(color: context.palette.onAccent),
                        ),
                      ],
                    ],
                  ),
                ),
                LucideIcon(LucideGlyph.chevronRight, color: context.palette.onAccent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The phone number linked to an e-mail account, grouped
/// (`+998 90 123 45 67`).
class _LinkedPhoneCard extends StatelessWidget {
  const _LinkedPhoneCard(this.phone);
  final String phone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final number = formatUzPhone(phone);
    return LooklyCard(
      key: const Key('profile.linkedPhone'),
      child: Semantics(
        container: true,
        label: context.l10n.profilePhoneLabel(number),
        excludeSemantics: true,
        child: Row(
          children: [
            LucideIcon(LucideGlyph.smartphone, color: context.palette.accent),
            const SizedBox(width: AtlasSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.profilePhone,
                    style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                  ),
                  Text(
                    number,
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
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

/// What the user has in Lookly: clothes, saved outfits, conversations
/// ([ProfileCount]: "50+" for a full server list, a dash while unknown).
class _Stats extends StatelessWidget {
  const _Stats(this.counts);
  final ProfileCounts counts;

  @override
  Widget build(BuildContext context) {
    final cells = [
      (
        LucideGlyph.shirt,
        counts.clothes.text,
        context.l10n.profileStatClothes(counts.clothes.value ?? 0),
        'stats.wardrobe',
      ),
      (
        LucideGlyph.bookmark,
        counts.savedOutfits.text,
        context.l10n.profileStatSaved(counts.savedOutfits.value ?? 0),
        'stats.saved',
      ),
      (
        LucideGlyph.messageCircle,
        counts.conversations.text,
        context.l10n.profileStatChats(counts.conversations.value ?? 0),
        'stats.chats',
      ),
    ];
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: const Key('profile.stats'),
      padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.sm, horizontal: AtlasSpacing.xs),
      // The columns, with full-height hairlines laid over them (the columns'
      // own heights may differ when a label takes two lines).
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (glyph, value, label, key) in cells)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
                    child: Semantics(
                      key: Key('profile.$key'),
                      container: true,
                      label: '$value $label',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          LucideIcon(glyph, color: context.palette.accent),
                          const SizedBox(height: AtlasSpacing.xxs),
                          Text(
                            value,
                            style: text.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: context.palette.ink,
                              fontSize: 22,
                            ),
                          ),
                          // "saqlangan obraz" shrinks rather than breaking a word.
                          FittedTitle(
                            label,
                            header: false,
                            textAlign: TextAlign.center,
                            style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Positioned.fill(
            child: Row(
              children: [
                for (var i = 0; i < cells.length; i++) ...[
                  if (i > 0) Container(width: 1, color: context.palette.hairline),
                  const Expanded(child: SizedBox()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How much of the profile is filled in, and why it matters (gone once
/// everything is filled in).
class _Completion extends StatelessWidget {
  const _Completion({required this.steps, required this.hint});
  final List<bool> steps;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final done = steps.where((s) => s).length;
    if (done == steps.length) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final percent = (done * 100 / steps.length).round();
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasCards.gap),
      child: LooklyCard(
        key: const Key('profile.completion'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    context.l10n.profileCompletion(percent),
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                  ),
                ),
                Text(
                  '$done / ${steps.length}',
                  style: text.titleSmall?.copyWith(color: context.palette.accent, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: AtlasSpacing.xs),
            // A violet bar on a lavender track.
            LayoutBuilder(
              builder: (context, box) => Container(
                height: 10,
                decoration: BoxDecoration(
                  color: context.palette.accentSoft,
                  borderRadius: BorderRadius.circular(AtlasRadii.pill),
                ),
                alignment: Alignment.centerLeft,
                child: Container(
                  width: box.maxWidth * done / steps.length,
                  decoration: BoxDecoration(
                    gradient: context.palette.violetCard,
                    borderRadius: BorderRadius.circular(AtlasRadii.pill),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(hint, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// Liked and disliked styles or colours: "Yoqadi" lavender pills,
/// "Yoqmaydi" (with a "no" sign) outlined ones; colours start with a dot.
class _Preferences extends StatelessWidget {
  const _Preferences({
    required this.title,
    required this.liked,
    required this.disliked,
    required this.onEdit,
    this.swatches = const {},
  });
  final String title;
  final List<String> liked;
  final List<String> disliked;
  final Map<String, Color> swatches;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget pill(String label, {required bool liked}) {
      final swatch = swatches[label];
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: liked ? context.palette.accentSoft : context.palette.surface,
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          border: Border.all(color: liked ? context.palette.accentSoft : context.palette.hairline, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (swatch != null) ...[
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.palette.swatchRing),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                style: text.labelLarge?.copyWith(
                  color: liked ? context.palette.accentStrong : context.palette.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget group(String label, List<String> values, {required bool liked}) {
      final caption = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!liked) ...[
            LucideIcon(LucideGlyph.ban, size: 16, color: context.palette.textSecondary),
            const SizedBox(width: AtlasSpacing.xxs),
          ],
          Text(label, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
        ],
      );
      final Widget content = values.isEmpty
          ? Semantics(
              button: true,
              label: context.l10n.profileNotChosen,
              onTap: onEdit,
              excludeSemantics: true,
              child: InkWell(
                onTap: onEdit,
                borderRadius: BorderRadius.circular(AtlasRadii.pill),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: 1,
                    child: Text(
                      context.l10n.profileNotChosen,
                      style: text.labelLarge?.copyWith(color: context.palette.accent, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            )
          : Wrap(spacing: 6, runSpacing: 6, children: [for (final v in values) pill(v, liked: liked)]);
      return Padding(
        padding: const EdgeInsets.only(top: AtlasSpacing.sm),
        child: LayoutBuilder(
          builder: (context, box) {
            // The mockup: the caption beside the pills, in a column as wide
            // as "Yoqmaydi"; above them when that leaves too little room.
            final painter = TextPainter(
              text: TextSpan(text: context.l10n.profileDislikes, style: text.bodyMedium),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            final captionWidth = painter.width + 16 + AtlasSpacing.xxs + AtlasSpacing.xs;
            painter.dispose();
            if (box.maxWidth - captionWidth < 200) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  caption,
                  const SizedBox(height: AtlasSpacing.xxs),
                  content,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: captionWidth,
                  // In line with the pills' text, or with the 48 pt link.
                  child: Padding(
                    padding: EdgeInsets.only(top: values.isEmpty ? 14 : 5),
                    child: caption,
                  ),
                ),
                Expanded(child: content),
              ],
            );
          },
        ),
      );
    }

    return LooklyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
            ),
          ),
          group(context.l10n.profileLikes, liked, liked: true),
          // Dislikes are optional: shown only once there are some.
          if (disliked.isNotEmpty) group(context.l10n.profileDislikes, disliked, liked: false),
        ],
      ),
    );
  }
}

/// The colour profile: its season and undertone and, once analysed, the
/// first five colours that suit the user.
class _ColorProfileCard extends ConsumerWidget {
  const _ColorProfileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(colorProfileProvider);
    final text = Theme.of(context).textTheme;
    final on = ref.watch(featureSwitchesProvider.select((f) => f.colorProfile));
    final subtitle = switch (s.current) {
      _ when !on => UserMessages.featureDisabled,
      Analysed(:final profile) => context.l10n.profileSeasonTone(
        ProfileLabels.season(profile.season),
        ProfileLabels.undertone(profile.undertone),
      ),
      NotAnalysed() => context.l10n.profileColorNotYet,
      null when s.lock != null => context.l10n.premiumStateTitle,
      null when s.status == ColorProfileStatus.failed => context.l10n.profileColorLoadFailed,
      null => context.l10n.commonLoading,
    };
    final colors = switch (s.current) {
      Analysed(:final profile) => [
        for (final c in [...profile.recommendedColors, ...profile.neutralColors]) ?ProfileLabels.option(c),
      ].take(5).toList(),
      _ => const <ColorOption>[],
    };
    return LooklyCard(
      key: const Key('profile.color'),
      onTap: () => context.push(AtlasRoutes.profileColor),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: context.palette.accentSoft,
              borderRadius: BorderRadius.circular(AtlasCards.inner),
            ),
            child: Center(child: LucideIcon(LucideGlyph.palette, size: 28, color: context.palette.accent)),
          ),
          const SizedBox(width: AtlasSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.colorProfileTitle,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.palette.ink,
                    fontSize: 18,
                  ),
                ),
                Text(subtitle, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
                if (colors.isNotEmpty) ...[
                  const SizedBox(height: AtlasSpacing.xs),
                  Semantics(
                    label: context.l10n.profileSuitsLabel(colors.map((c) => c.label).join(', ')),
                    excludeSemantics: true,
                    child: Wrap(
                      spacing: AtlasSpacing.xs,
                      runSpacing: AtlasSpacing.xs,
                      children: [
                        for (final c in colors)
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: c.swatch,
                              shape: BoxShape.circle,
                              border: Border.all(color: context.palette.surface, width: 2),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          LucideIcon(LucideGlyph.chevronRight, color: context.palette.ink),
        ],
      ),
    );
  }
}

/// "Hisobni o‘chirish": quieter than the rows above, in muted red.
class _DeleteAccountRow extends StatelessWidget {
  const _DeleteAccountRow({required this.onTap});

  /// Null while signing out.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.l10n.profileDeleteAccount,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        key: const Key('profile.delete'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AtlasCards.inner),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Center(child: LucideIcon(LucideGlyph.trash, size: 22, color: context.palette.error)),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Text(
                    context.l10n.profileDeleteAccount,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700, color: context.palette.error, fontSize: 17),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
