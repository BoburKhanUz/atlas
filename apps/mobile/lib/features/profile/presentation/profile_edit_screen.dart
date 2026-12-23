import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/profile/birth_date_field.dart';
import '../../../core/profile/options.dart';
import '../../../core/profile/profile_data.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_choice_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../providers.dart';
import 'profile_edit_controller.dart';

/// Name and style/colour preferences. Gender, fit, height and the other
/// body fields are not here: the API does not let the app read them back
/// yet, and they are never overwritten blindly.
class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final _name = TextEditingController();
  bool _seeded = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(profileEditControllerProvider);
    final c = ref.read(profileEditControllerProvider.notifier);
    ref.listen(profileEditControllerProvider.select((x) => x.status), (_, status) {
      if (status == ProfileEditStatus.saved && context.canPop()) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.profileSaved)));
        context.pop();
      }
    });
    final draft = s.draft;
    if (draft != null && !_seeded) {
      _seeded = true;
      _name.text = draft.name;
    }
    final saving = s.status == ProfileEditStatus.saving;
    final text = Theme.of(context).textTheme;

    final Widget body;
    if (s.status == ProfileEditStatus.loading) {
      body = const LoadingView(items: 2);
    } else if (s.status == ProfileEditStatus.loadFailed || draft == null) {
      body = ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.retryLoad);
    } else {
      final problem = draft.problem;
      final limit = context.l10n.profileEditListLimit(ProfileLimits.listMax);
      body = LayoutBuilder(
        builder: (context, page) => Column(
          children: [
            Expanded(
              child: FadedEdges(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AtlasSpacing.screen,
                    AtlasSpacing.sm,
                    AtlasSpacing.screen,
                    AtlasSpacing.md,
                  ),
                  children: [
                    LooklyCard(
                      key: const Key('profileEdit.nameCard'),
                      padding: const EdgeInsets.fromLTRB(
                        AtlasCards.padding,
                        AtlasSpacing.sm,
                        AtlasCards.padding,
                        AtlasSpacing.xs,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.l10n.profileEditName,
                            style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
                          ),
                          const SizedBox(height: AtlasSpacing.xs),
                          TextField(
                            key: const Key('profileEdit.name'),
                            controller: _name,
                            enabled: !saving,
                            maxLength: ProfileLimits.nameMax,
                            textCapitalization: TextCapitalization.words,
                            style: text.bodyLarge?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w600),
                            // Not read aloud on every keystroke; the field itself
                            // tells a screen reader its 60 limit.
                            buildCounter: (context, {required currentLength, required isFocused, maxLength}) =>
                                ExcludeSemantics(
                                  child: Text(
                                    '$currentLength / $maxLength',
                                    style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                                  ),
                                ),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: context.palette.lilac,
                              border: const OutlineInputBorder(
                                borderRadius: AtlasRadii.control,
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: const OutlineInputBorder(
                                borderRadius: AtlasRadii.control,
                                borderSide: BorderSide.none,
                              ),
                              disabledBorder: const OutlineInputBorder(
                                borderRadius: AtlasRadii.control,
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: AtlasRadii.control,
                                borderSide: BorderSide(color: context.palette.accentVivid, width: 1.5),
                              ),
                              errorMaxLines: 2,
                              errorText: problem == ProfileProblem.nameEmpty
                                  ? context.l10n.profileEditNameEmpty
                                  : problem == ProfileProblem.nameTooLong
                                  ? context.l10n.profileEditNameMax(ProfileLimits.nameMax)
                                  : null,
                            ),
                            onChanged: (v) => c.edit((d) => d.withName(v)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.sm),
                    LooklyCard(
                      key: const Key('profileEdit.birthDateCard'),
                      padding: const EdgeInsets.fromLTRB(
                        AtlasCards.padding,
                        AtlasSpacing.sm,
                        AtlasCards.padding,
                        AtlasSpacing.sm,
                      ),
                      child: BirthDateField(
                        keyPrefix: 'profileEdit',
                        titled: true,
                        value: draft.birthDate,
                        accepted: s.original?.birthDate,
                        enabled: !saving,
                        errorText: s.birthDateError,
                        onChanged: (v) => c.edit((d) => d.withBirthDate(v)),
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.sm),
                    ChoiceCard(
                      key: const Key('profileEdit.likedStyles'),
                      glyph: LucideGlyph.thumbsUp,
                      title: context.l10n.profileEditLikedStyles,
                      child: OptionChips<StyleOption>(
                        options: StyleOption.values,
                        label: (o) => o.label,
                        isSelected: draft.preferredStyles.contains,
                        onToggle: (o) => c.edit((d) => d.togglePreferredStyle(o)),
                        enabled: !saving,
                        keyOf: (o) => 'profileEdit.likedStyle.${o.name}',
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.sm),
                    ChoiceCard(
                      key: const Key('profileEdit.dislikedStyles'),
                      glyph: LucideGlyph.thumbsDown,
                      title: context.l10n.profileEditDislikedStyles,
                      child: OptionChips<StyleOption>(
                        options: StyleOption.values,
                        label: (o) => o.label,
                        isSelected: draft.dislikedStyles.contains,
                        onToggle: (o) => c.edit((d) => d.toggleDislikedStyle(o)),
                        enabled: !saving,
                        keyOf: (o) => 'profileEdit.dislikedStyle.${o.name}',
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.sm),
                    ChoiceCard(
                      key: const Key('profileEdit.likedColors'),
                      glyph: LucideGlyph.heart,
                      title: context.l10n.profileEditFavColors,
                      subtitle: limit,
                      child: OptionChips<ColorOption>(
                        options: ColorOption.values,
                        label: (o) => o.label,
                        swatch: (o) => o.swatch,
                        isSelected: draft.favoriteColors.contains,
                        onToggle: (o) => c.edit((d) => d.toggleFavoriteColor(o)),
                        enabled: !saving,
                        maxSelected: ProfileLimits.listMax,
                        keyOf: (o) => 'profileEdit.likedColor.${o.name}',
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.sm),
                    ChoiceCard(
                      key: const Key('profileEdit.dislikedColors'),
                      glyph: LucideGlyph.thumbsDown,
                      title: context.l10n.profileEditDislikedColors,
                      subtitle: limit,
                      child: OptionChips<ColorOption>(
                        options: ColorOption.values,
                        label: (o) => o.label,
                        swatch: (o) => o.swatch,
                        isSelected: draft.dislikedColors.contains,
                        onToggle: (o) => c.edit((d) => d.toggleDislikedColor(o)),
                        enabled: !saving,
                        maxSelected: ProfileLimits.listMax,
                        keyOf: (o) => 'profileEdit.dislikedColor.${o.name}',
                      ),
                    ),
                    const SizedBox(height: AtlasSpacing.md),
                    Padding(
                      key: const Key('profileEdit.bodyNote'),
                      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LucideIcon(LucideGlyph.info, size: 22, color: context.palette.accent),
                          const SizedBox(width: AtlasSpacing.sm),
                          Expanded(
                            child: Text(
                              context.l10n.profileEditNotHere,
                              style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AtlasSpacing.screen,
                AtlasSpacing.xs,
                AtlasSpacing.screen,
                AtlasSpacing.md + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (s.status == ProfileEditStatus.failed)
                    // At most a third of the page (keyboard up, large text): the
                    // reason scrolls rather than push the pill off the screen.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: page.maxHeight / 3),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: AtlasSpacing.xs),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            // The date's refusal is said under its field, not twice.
                            context.l10n.profileEditChangesKept(
                              s.birthDateError != null
                                  ? context.l10n.candidateSaveFailed
                                  : s.failure?.userMessage ?? context.l10n.candidateSaveFailed,
                            ),
                            key: const Key('profileEdit.failure'),
                            textAlign: TextAlign.center,
                            style: text.bodyMedium?.copyWith(color: context.palette.error, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                  LooklyPillButton(
                    key: const Key('profileEdit.save'),
                    label: s.status == ProfileEditStatus.failed ? context.l10n.commonRetry : context.l10n.commonSave,
                    glyph: s.status == ProfileEditStatus.failed ? LucideGlyph.refresh : LucideGlyph.check,
                    expand: true,
                    loading: saving,
                    onPressed: problem == null && !c.tooYoung(draft) ? c.save : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                LooklyTopBar(
                  title: context.l10n.profileEditTitle,
                  backKey: const Key('profileEdit.back'),
                  onBack: saving ? null : () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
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
