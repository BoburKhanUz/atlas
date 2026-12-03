import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/uzbek_date.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_header_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../../legal/data/legal_repository.dart' show LegalDocumentKind;
import '../../onboarding/data/options.dart';
import '../../outfits/presentation/outfit_list_controller.dart';
import '../../outfits/providers.dart';
import '../../stylist/presentation/conversation_list_controller.dart';
import '../../stylist/providers.dart';
import '../../wardrobe/providers.dart';
import '../data/color_profile_repository.dart';
import '../providers.dart';
import 'color_profile_controller.dart';
import 'profile_controller.dart';
import 'profile_labels.dart';

/// The Profile tab (the owner's mockup `design/m5-profile.png`): who you are,
/// what you have in Lookly, how complete the profile is, your colour profile
/// and preferences, the documents and the account.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(profileProvider);
    final auth = ref.watch(authStateProvider);
    final p = s.profile;
    void edit() => context.push(AtlasRoutes.profileEdit);
    Widget boxed(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
      sliver: SliverToBoxAdapter(child: child),
    );

    return AtlasPage(
      title: 'Profil',
      backdrop: AtlasColors.homeBackdrop,
      header: const LooklyHeaderCard(title: 'Profil'),
      onRefresh: () async {
        await Future.wait([
          ref.read(profileProvider.notifier).refresh(),
          ref.read(colorProfileProvider.notifier).refresh(),
        ]);
      },
      slivers: [
        if (s.status == ProfileStatus.loading)
          boxed(const SizedBox(height: 420, child: LoadingView(items: 2)))
        else if (p == null)
          boxed(
            SizedBox(
              height: 420,
              child: s.failure is NoNetworkFailure
                  ? OfflineStateView(onRetry: ref.read(profileProvider.notifier).refresh)
                  : ErrorStateView(
                      message: s.failure?.userMessage ?? 'Yuklab bo‘lmadi.',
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
                _ProfileHeader(name: p.name, email: p.email, since: p.createdAt, onTap: edit),
                const SizedBox(height: AtlasCards.gap),
                const _Stats(),
                const SizedBox(height: AtlasCards.gap),
                _Completion(
                  steps: [
                    p.name != null && p.name!.trim().isNotEmpty,
                    p.preferredStyles.isNotEmpty,
                    p.favoriteColors.isNotEmpty,
                    ref.watch(colorProfileProvider.select((c) => c.current is Analysed)),
                  ],
                ),
                const _ColorProfileCard(),
                const SizedBox(height: AtlasCards.gap),
                _Preferences(
                  title: 'Uslub',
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
                  title: 'Ranglar',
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
                  label: 'Afzalliklarni tahrirlash',
                  icon: Icons.edit_outlined,
                  expand: true,
                  onPressed: edit,
                ),
                const SizedBox(height: AtlasSpacing.md),
                LooklyCard(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  child: Column(
                    children: [
                      for (final (i, kind) in LegalDocumentKind.values.indexed)
                        _SettingsRow(
                          key: Key('profile.${kind.name}'),
                          glyph: kind == LegalDocumentKind.privacy ? LucideGlyph.shield : LucideGlyph.fileText,
                          label: kind.label,
                          divider: i > 0,
                          onTap: () => context.push(AtlasRoutes.legal(kind)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AtlasCards.gap),
                LooklyCard(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xxs),
                  child: _SettingsRow(
                    key: const Key('profile.logout'),
                    glyph: LucideGlyph.logOut,
                    label: 'Chiqish',
                    loading: auth is LoggingOut,
                    onTap: auth is LoggingOut ? null : () => ref.read(sessionControllerProvider).logout(),
                  ),
                ),
                const SizedBox(height: AtlasSpacing.xs),
                _DeleteAccountRow(onTap: () => context.push(AtlasRoutes.profileDelete)),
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
  const _ProfileHeader({required this.name, required this.email, required this.since, required this.onTap});
  final String? name;
  final String email;
  final DateTime? since;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final trimmed = name?.trim();
    final hasName = trimmed != null && trimmed.isNotEmpty;
    return Material(
      key: const Key('profile.card'),
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: AtlasColors.violetCard,
          borderRadius: BorderRadius.circular(AtlasCards.radius),
          boxShadow: AtlasShadows.glow,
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
                  decoration: const BoxDecoration(color: AtlasColors.surface, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: hasName
                      ? Text(
                          trimmed.characters.first.toUpperCase(),
                          style: text.headlineMedium?.copyWith(
                            color: AtlasColors.accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 30,
                          ),
                        )
                      : const LucideIcon(LucideGlyph.userRound, size: 30, color: AtlasColors.accent),
                ),
                const SizedBox(width: AtlasSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasName ? trimmed : 'Ismingizni kiriting',
                        key: const Key('profile.name'),
                        style: text.headlineSmall?.copyWith(
                          color: AtlasColors.onAccent,
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                        ),
                      ),
                      const SizedBox(height: 2),
                      // An address has no spaces to break at: it shrinks to fit instead.
                      FittedTitle(
                        email,
                        key: const Key('profile.email'),
                        header: false,
                        style: text.bodyLarge?.copyWith(color: AtlasColors.onInkMuted),
                      ),
                      if (since != null) ...[
                        const SizedBox(height: AtlasSpacing.xxs),
                        Text(
                          'Lookly bilan ${uzbekMonthYear(since!.toLocal())} dan beri',
                          key: const Key('profile.since'),
                          style: text.bodySmall?.copyWith(color: AtlasColors.onAccent),
                        ),
                      ],
                    ],
                  ),
                ),
                const LucideIcon(LucideGlyph.chevronRight, color: AtlasColors.onAccent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the user has in Lookly: clothes, saved outfits, conversations.
/// The lists the server sends are capped (50), so a full list reads "50+".
class _Stats extends ConsumerWidget {
  const _Stats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wardrobe = ref.watch(wardrobeListProvider.select((s) => s.overview));
    final saved = ref.watch(outfitListProvider(true));
    final chats = ref.watch(conversationListProvider);
    String count(int n, {required bool known, bool more = false}) => !known ? '—' : (more ? '$n+' : '$n');
    final savedKnown = saved.status != OutfitListStatus.loading && saved.status != OutfitListStatus.failed;
    final chatsKnown = chats.status != ConversationListStatus.loading && chats.status != ConversationListStatus.failed;
    final cells = [
      (
        LucideGlyph.shirt,
        count(wardrobe?.count ?? 0, known: wardrobe != null, more: wardrobe?.more ?? false),
        'kiyim',
        'stats.wardrobe',
      ),
      (
        LucideGlyph.bookmark,
        count(saved.outfits.length, known: savedKnown, more: saved.outfits.length >= listCap),
        'saqlangan obraz',
        'stats.saved',
      ),
      (
        LucideGlyph.messageCircle,
        count(chats.conversations.length, known: chatsKnown, more: chats.conversations.length >= listCap),
        'suhbat',
        'stats.chats',
      ),
    ];
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: const Key('profile.stats'),
      padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.sm, horizontal: AtlasSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (glyph, value, label, key)) in cells.indexed)
            Expanded(
              // A hairline between the columns.
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: i == 0 ? null : const Border(left: BorderSide(color: AtlasColors.hairline)),
                ),
                child: Semantics(
                  key: Key('profile.$key'),
                  container: true,
                  label: '$value $label',
                  excludeSemantics: true,
                  child: Column(
                    children: [
                      LucideIcon(glyph, color: AtlasColors.accent),
                      const SizedBox(height: AtlasSpacing.xxs),
                      Text(
                        value,
                        style: text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AtlasColors.ink,
                          fontSize: 22,
                        ),
                      ),
                      // "saqlangan obraz" shrinks rather than breaking a word.
                      FittedTitle(
                        label,
                        header: false,
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(color: AtlasColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The most outfits and conversations the server lists.
  static const listCap = 50;
}

/// How much of the profile is filled in, and why it matters (gone once
/// everything is filled in).
class _Completion extends StatelessWidget {
  const _Completion({required this.steps});
  final List<bool> steps;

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
                    'Profil $percent% to‘ldirilgan',
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                  ),
                ),
                Text(
                  '$done / ${steps.length}',
                  style: text.titleSmall?.copyWith(color: AtlasColors.accent, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: AtlasSpacing.xs),
            // A violet bar on a lavender track.
            LayoutBuilder(
              builder: (context, box) => Container(
                height: 10,
                decoration: BoxDecoration(
                  color: AtlasColors.accentSoft,
                  borderRadius: BorderRadius.circular(AtlasRadii.pill),
                ),
                alignment: Alignment.centerLeft,
                child: Container(
                  width: box.maxWidth * done / steps.length,
                  decoration: BoxDecoration(
                    gradient: AtlasColors.violetCard,
                    borderRadius: BorderRadius.circular(AtlasRadii.pill),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              'Ism, uslub, ranglar va rang profilini to‘ldiring — tavsiyalar aniqroq bo‘ladi.',
              style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
            ),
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
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 6),
        decoration: BoxDecoration(
          color: liked ? AtlasColors.accentSoft : AtlasColors.surface,
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          border: Border.all(color: liked ? AtlasColors.accentSoft : AtlasColors.hairline, width: 1.5),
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
                  border: Border.all(color: AtlasColors.hairline),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                style: text.labelLarge?.copyWith(
                  color: liked ? AtlasColors.accentStrong : AtlasColors.ink,
                  fontWeight: FontWeight.w600,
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
            const LucideIcon(LucideGlyph.ban, size: 16, color: AtlasColors.textSecondary),
            const SizedBox(width: AtlasSpacing.xxs),
          ],
          Text(label, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
        ],
      );
      final Widget content = values.isEmpty
          ? Semantics(
              button: true,
              label: 'Hali tanlanmagan — tanlash',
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
                      'Hali tanlanmagan — tanlash',
                      style: text.labelLarge?.copyWith(color: AtlasColors.accent, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            )
          : Wrap(
              spacing: AtlasSpacing.xs,
              runSpacing: AtlasSpacing.xs,
              children: [for (final v in values) pill(v, liked: liked)],
            );
      return Padding(
        padding: const EdgeInsets.only(top: AtlasSpacing.sm),
        child: LayoutBuilder(
          builder: (context, box) {
            // The mockup: the caption beside the pills, in a column as wide
            // as "Yoqmaydi"; above them when that leaves too little room.
            final painter = TextPainter(
              text: TextSpan(text: 'Yoqmaydi', style: text.bodyMedium),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            final captionWidth = painter.width + 16 + AtlasSpacing.xxs + AtlasSpacing.sm;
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
                  child: Padding(padding: const EdgeInsets.only(top: 6), child: caption),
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
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 20),
            ),
          ),
          group('Yoqadi', liked, liked: true),
          // Dislikes are optional: shown only once there are some.
          if (disliked.isNotEmpty) group('Yoqmaydi', disliked, liked: false),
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
    final subtitle = switch (s.current) {
      Analysed(:final profile) =>
        '${ProfileLabels.season(profile.season)} · ${ProfileLabels.undertone(profile.undertone)} ton',
      NotAnalysed() => 'Hali aniqlanmagan',
      null when s.status == ColorProfileStatus.failed => 'Yuklab bo‘lmadi',
      null => 'Yuklanmoqda…',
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
              color: AtlasColors.accentSoft,
              borderRadius: BorderRadius.circular(AtlasCards.inner),
            ),
            child: const Center(child: LucideIcon(LucideGlyph.palette, size: 28, color: AtlasColors.accent)),
          ),
          const SizedBox(width: AtlasSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rang profili',
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink, fontSize: 18),
                ),
                Text(subtitle, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
                if (colors.isNotEmpty) ...[
                  const SizedBox(height: AtlasSpacing.xs),
                  Semantics(
                    container: true,
                    label: 'Sizga mos ranglar: ${colors.map((c) => c.label).join(', ')}',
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
                              border: Border.all(color: AtlasColors.surface, width: 2),
                              boxShadow: AtlasShadows.thumbnail,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const LucideIcon(LucideGlyph.chevronRight, color: AtlasColors.ink),
        ],
      ),
    );
  }
}

/// A row of the settings cards: a Lucide icon on a lavender tile, the
/// label, a chevron (or a spinner while it works); 56 pt tall.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.divider = false,
    this.loading = false,
  });
  final LucideGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final bool divider;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (divider) const Divider(height: 1, thickness: 1, color: AtlasColors.hairline, indent: 56),
        Semantics(
          button: true,
          label: label,
          enabled: onTap != null,
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AtlasCards.inner),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: AtlasColors.accentSoft, borderRadius: BorderRadius.circular(12)),
                    child: Center(child: LucideIcon(glyph, size: 22, color: AtlasColors.accent)),
                  ),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.ink, fontSize: 17),
                    ),
                  ),
                  if (loading)
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AtlasColors.accent),
                    )
                  else
                    const LucideIcon(LucideGlyph.chevronRight, color: AtlasColors.ink),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Hisobni o‘chirish": quieter than the rows above, in muted red.
class _DeleteAccountRow extends StatelessWidget {
  const _DeleteAccountRow({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Hisobni o‘chirish',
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
                const SizedBox(
                  width: 44,
                  child: Center(child: LucideIcon(LucideGlyph.trash, size: 22, color: AtlasColors.error)),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Text(
                    'Hisobni o‘chirish',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.error, fontSize: 17),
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
