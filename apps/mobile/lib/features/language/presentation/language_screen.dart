import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/language/app_language.dart';
import '../../../core/language/providers.dart';
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import 'language_option.dart';

/// The first screen of a new install, before the intro slides and sign-in
/// (`design/m3-language-screen.jpg`): the three languages with the proposed
/// one chosen, so one tap on "Davom etish" continues. A tap on a language
/// shows the screen in it at once; it is kept with "Davom etish".
///
/// The illustration's background is near-white, so in the light look the
/// page is white. In the dark look the picture is the copy with that white
/// removed (`tool/design/language_dark.py`), straight on the dark page: no
/// white rectangle and no card (owner, 2026-12-23). On a short phone or with
/// large text the illustration shrinks, and is left out when too little room
/// is left: the choices and the button stay in view.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  static const illustration = 'assets/illustrations/language.webp';
  static const illustrationDark = 'assets/illustrations/language_dark.webp';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appLanguageControllerProvider);
    final chosen = ref.watch(appLanguageProvider);
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: IllustratedPage.backgroundOf(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: FadedEdges(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AtlasSpacing.screen,
                        AtlasSpacing.lg,
                        AtlasSpacing.screen,
                        // The fade at the bottom falls on empty room.
                        AtlasSpacing.lg,
                      ),
                      sliver: SliverFillRemaining(
                        hasScrollBody: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(child: AtlasLogo(size: 44)),
                            const SizedBox(height: AtlasSpacing.lg),
                            Semantics(
                              header: true,
                              child: Text(
                                l.languageScreenTitle,
                                key: const Key('language.title'),
                                textAlign: TextAlign.center,
                                style: text.headlineMedium?.copyWith(
                                  color: context.palette.ink,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 30,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            const SizedBox(height: AtlasSpacing.sm),
                            Text(
                              l.languageScreenSubtitle,
                              textAlign: TextAlign.center,
                              style: text.bodyLarge?.copyWith(
                                color: context.palette.textSecondary,
                                fontSize: 17,
                                height: 1.4,
                              ),
                            ),
                            Expanded(
                              child: _ShrinkingPicture(
                                key: const Key('language.illustration'),
                                minHeight: 96,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.md),
                                  child: ExcludeSemantics(
                                    child: Image(
                                      image: AssetImage(context.palette.isDark ? illustrationDark : illustration),
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: AtlasSpacing.md),
                            for (final language in AppLanguage.values) ...[
                              LanguageOption(
                                key: Key('language.${language.name}'),
                                language: language,
                                selected: language == chosen,
                                badge: LanguageBadge.flag,
                                line: language.lineIn(l),
                                lineInLanguage: true,
                                onTap: () => controller.select(language),
                              ),
                              if (language != AppLanguage.values.last) const SizedBox(height: AtlasSpacing.sm),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AtlasSpacing.screen,
                AtlasSpacing.xs,
                AtlasSpacing.screen,
                AtlasSpacing.md,
              ),
              child: LooklyPillButton(
                tapKey: const Key('language.continue'),
                label: l.commonContinue,
                large: true,
                expand: true,
                onPressed: controller.confirm,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Takes the room its parent gives (an [Expanded] child), and draws nothing
/// when that is less than [minHeight]. Its intrinsic height is zero, so a
/// [SliverFillRemaining] sizes the page by the rest: the page scrolls only
/// when the rest does not fit, and then the picture is left out.
class _ShrinkingPicture extends SingleChildRenderObjectWidget {
  const _ShrinkingPicture({super.key, required this.minHeight, required Widget super.child});

  final double minHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderShrinkingPicture(minHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderShrinkingPicture renderObject) =>
      renderObject.minHeight = minHeight;
}

class _RenderShrinkingPicture extends RenderProxyBox {
  _RenderShrinkingPicture(this._minHeight);

  double _minHeight;
  bool _shown = false;

  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.biggest.isFinite ? constraints.biggest : constraints.smallest;

  @override
  void performLayout() {
    _shown = constraints.hasBoundedHeight && constraints.maxHeight >= _minHeight;
    if (_shown) {
      child!.layout(BoxConstraints.tight(constraints.biggest), parentUsesSize: true);
      size = constraints.biggest;
    } else {
      child!.layout(BoxConstraints.tight(Size.zero));
      size = constraints.smallest;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shown) super.paint(context, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _shown && super.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown) super.visitChildrenForSemantics(visitor);
  }
}
