import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/uz_phone.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/language/app_language.dart';
import '../../../core/language/providers.dart';
import '../../../core/legal/legal_document_kind.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/subscription/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/color_profile.dart';
import '../domain/profile_counts.dart';
import '../providers.dart';
import 'profile_controller.dart';
import 'theme_setting.dart';

/// The Profile (owner's canvas, 2026-12-30), opened over the tabs by
/// [ProfileButton]: who you are, what you have in Lookly, Premium, and the
/// settings in groups of rows; the documents and the account below them.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({
    super.key,
    required this.counts,
    required this.refreshCounts,
    required this.onSavedOutfits,
    this.reminder,
    this.premium,
  });

  /// What the user has in the other tabs (the app reads their lists: Profile
  /// imports no other feature).
  final ProfileCounts counts;

  /// Loads those lists again (pull to refresh).
  final Future<void> Function() refreshCounts;

  /// Opens the saved outfits (the app layer knows their tab).
  final VoidCallback onSavedOutfits;

  /// The morning reminder's row (the app layer owns the reminder).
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
    // While the owner has it off, only who linked one before finds it.
    final telegramOn = ref.watch(featureSwitchesProvider.select((f) => f.telegramNotifications));
    final telegramLinked = ref.watch(telegramLinkProvider.select((t) => t.link?.linked));
    final details = [
      p?.name?.trim().isNotEmpty ?? false,
      p?.birthDate != null,
      p?.preferredStyles.isNotEmpty ?? false,
      p?.favoriteColors.isNotEmpty ?? false,
    ];
    // The colour profile counts only while it is switched on, and then once
    // it is known, so a complete profile never flashes "4 / 5" while it loads.
    final filled = !colorOn
        ? details
        : switch (ref.watch(colorProfileProvider.select((c) => c.current))) {
            null => null,
            final colour => [...details, colour is Analysed],
          };
    final leaving = auth is LoggingOut;
    final language = ref.watch(appLanguageProvider).nameIn(context.l10n);
    void edit() => context.push(AtlasRoutes.profileEdit);
    // Opened by its address there is no tab under it.
    void leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.home);
    Widget boxed(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
      sliver: SliverToBoxAdapter(child: child),
    );

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: AtlasPage(
        title: context.l10n.profileTitle,
        header: LooklyTopBar(title: context.l10n.profileTitle, backKey: const Key('profile.back'), onBack: leave),
        // The numbers come from the other tabs' lists: a pull refreshes them
        // too, so one that failed is tried again.
        onRefresh: () async {
          await Future.wait([
            ref.read(profileProvider.notifier).refresh(),
            ref.read(colorProfileProvider.notifier).refresh(),
            refreshCounts(),
            // A purchase on another phone, or the owner's switch.
            ref.read(subscriptionProvider.notifier).refresh(),
            ref.read(telegramLinkProvider.notifier).refresh(),
            ref.read(featureSwitchesProvider.notifier).recheck(AppFeature.telegramNotifications),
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
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 14, AtlasSpacing.screen, 0),
              sliver: SliverList.list(
                children: [
                  if (s.failure case final failure?)
                    RefreshFailedBanner(
                      message: failure.userMessage,
                      onRetry: ref.read(profileProvider.notifier).refresh,
                    ),
                  _ProfileHeader(name: p.name, email: p.email, phone: p.phone, onEdit: leaving ? null : edit),
                  const SizedBox(height: AtlasSpacing.md),
                  _Stats(counts, onSavedOutfits: onSavedOutfits),
                  const SizedBox(height: AtlasSpacing.md),
                  ?premium,
                  LooklyRowGroup(
                    children: [
                      LooklySettingsRow(
                        key: const Key('profile.style'),
                        glyph: LucideGlyph.palette,
                        label: context.l10n.profileStyleAndColors,
                        // How much of the profile is filled in.
                        value: filled == null ? null : '${filled.where((d) => d).length} / ${filled.length}',
                        onTap: leaving ? null : edit,
                      ),
                      if (colorOn)
                        LooklySettingsRow(
                          key: const Key('profile.color'),
                          glyph: LucideGlyph.contrast,
                          label: context.l10n.colorProfileTitle,
                          onTap: () => context.push(AtlasRoutes.profileColor),
                        ),
                      LooklySettingsRow(
                        key: const Key('profile.wardrobeStats'),
                        glyph: LucideGlyph.chartColumn,
                        label: context.l10n.profileWardrobeStats,
                        onTap: () => context.push(AtlasRoutes.profileStats),
                      ),
                    ],
                  ),
                  const SizedBox(height: AtlasSpacing.md),
                  LooklyRowGroup(
                    children: [
                      ?reminder,
                      // The app's look (M4): the phone's, light or dark.
                      const ThemeSetting(),
                      LooklySettingsRow(
                        key: const Key('profile.language'),
                        glyph: LucideGlyph.languages,
                        label: context.l10n.languageSettingsTitle,
                        value: language,
                        onTap: () => context.push(AtlasRoutes.profileLanguage),
                      ),
                    ],
                  ),
                  const SizedBox(height: AtlasSpacing.md),
                  LooklyRowGroup(
                    children: [
                      // The account's phone number and e-mail address (AU).
                      LooklySettingsRow(
                        key: const Key('profile.signInMethods'),
                        glyph: LucideGlyph.keyRound,
                        label: context.l10n.signInMethodsTitle,
                        onTap: leaving ? null : () => context.push(AtlasRoutes.profileSignInMethods),
                      ),
                      if (telegramOn || telegramLinked == true)
                        LooklySettingsRow(
                          key: const Key('profile.telegram'),
                          glyph: LucideGlyph.send,
                          label: context.l10n.telegramTitle,
                          value: switch (telegramLinked) {
                            true => context.l10n.telegramLinkedValue,
                            false => context.l10n.signInMethodNone,
                            null => null,
                          },
                          onTap: leaving ? null : () => context.push(AtlasRoutes.profileTelegram),
                        ),
                      LooklySettingsRow(
                        key: const Key('profile.consents'),
                        glyph: LucideGlyph.shieldCheck,
                        label: context.l10n.consentsTitle,
                        onTap: () => context.push(AtlasRoutes.profileConsents),
                      ),
                    ],
                  ),
                  const SizedBox(height: AtlasSpacing.md),
                  LooklyRowGroup(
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
                          onTap: () => context.push(AtlasRoutes.legal(kind)),
                        ),
                    ],
                  ),
                  const SizedBox(height: AtlasSpacing.md),
                  LooklyRowGroup(
                    children: [
                      LooklySettingsRow(
                        key: const Key('profile.logout'),
                        glyph: LucideGlyph.logOut,
                        label: context.l10n.profileSignOut,
                        loading: leaving,
                        onTap: leaving ? null : () => ref.read(sessionControllerProvider).logout(),
                      ),
                      LooklySettingsRow(
                        key: const Key('profile.delete'),
                        glyph: LucideGlyph.trash,
                        label: context.l10n.profileDeleteAccount,
                        danger: true,
                        onTap: leaving ? null : () => context.push(AtlasRoutes.profileDelete),
                      ),
                    ],
                  ),
                  const SizedBox(height: AtlasSpacing.lg),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Who the user is: the letter, the name, the number or address, and the
/// pencil.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.name, required this.email, required this.phone, required this.onEdit});
  final String? name;

  /// The number is shown when there is one; an account made by e-mail shows
  /// its address instead.
  final String? email;
  final String? phone;

  /// Null while signing out.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final trimmed = name?.trim();
    final hasName = trimmed != null && trimmed.isNotEmpty;
    final contact = text.bodyMedium?.copyWith(fontSize: 14, height: 1.45, color: p.textSecondary);
    return Row(
      key: const Key('profile.card'),
      children: [
        ExcludeSemantics(
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: p.accentFill, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: hasName
                ? Text(
                    trimmed.characters.first.toUpperCase(),
                    textScaler: TextScaler.noScaling,
                    style: text.headlineSmall?.copyWith(color: p.onAccent, fontWeight: FontWeight.w800, fontSize: 24),
                  )
                : LucideIcon(LucideGlyph.userRound, size: 28, color: p.onAccent),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A long name shrinks to keep each word whole, never "Karimo / va".
              FittedTitle(
                hasName ? trimmed : context.l10n.profileEnterName,
                key: const Key('profile.name'),
                style: text.headlineSmall?.copyWith(
                  color: p.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                  height: 1.2,
                  letterSpacing: -0.44,
                ),
              ),
              const SizedBox(height: 1),
              // An address has no spaces: it may wrap after "@" and each "." (an
              // invisible break there), never shrink or be cut.
              if (phone case final phone?)
                Text(formatUzPhone(phone), key: const Key('profile.phone'), style: contact)
              else if (email case final email?)
                Text(
                  email.replaceAllMapped(RegExp('[@.]'), (m) => '${m[0]}\u200B'),
                  key: const Key('profile.email'),
                  semanticsLabel: email,
                  style: contact,
                ),
            ],
          ),
        ),
        const SizedBox(width: AtlasSpacing.sm),
        RoundIconButton(
          key: const Key('profile.edit'),
          glyph: LucideGlyph.pencil,
          label: context.l10n.profileEditPreferences,
          onPressed: onEdit,
        ),
      ],
    );
  }
}

/// What the user has in Lookly: clothes, saved outfits, conversations
/// ([ProfileCount]: "50+" for a full server list, a dash while unknown). Each
/// opens its tab.
class _Stats extends StatelessWidget {
  const _Stats(this.counts, {required this.onSavedOutfits});
  final ProfileCounts counts;
  final VoidCallback onSavedOutfits;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final cells = [
      (
        counts.clothes.text,
        l.profileStatClothes(counts.clothes.value ?? 0),
        'stats.wardrobe',
        () => context.go(AtlasRoutes.wardrobe),
      ),
      (counts.savedOutfits.text, l.profileStatSaved(counts.savedOutfits.value ?? 0), 'stats.saved', onSavedOutfits),
      (
        counts.conversations.text,
        l.profileStatChats(counts.conversations.value ?? 0),
        'stats.chats',
        () => context.go(AtlasRoutes.stylist),
      ),
    ];
    final text = Theme.of(context).textTheme;
    return Padding(
      key: const Key('profile.stats'),
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (value, label, key, open)) in cells.indexed) ...[
            if (i > 0) const SizedBox(width: AtlasSpacing.sm),
            Expanded(
              child: Semantics(
                key: Key('profile.$key'),
                container: true,
                button: true,
                label: '$value $label',
                onTap: open,
                excludeSemantics: true,
                child: InkWell(
                  onTap: open,
                  borderRadius: AtlasRadii.box,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.palette.ink,
                            fontSize: 22,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        // "saqlangan obraz" shrinks rather than breaking a word.
                        FittedTitle(
                          label,
                          header: false,
                          style: text.bodySmall?.copyWith(
                            fontSize: 13,
                            height: 1.4,
                            color: context.palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
