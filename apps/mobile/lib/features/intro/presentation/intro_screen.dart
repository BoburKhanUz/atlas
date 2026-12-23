import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../providers.dart';

/// One intro slide: the owner's illustration and its words (apps/mobile/
/// design/m5-intro-*.jpg).
@immutable
class _Slide {
  const _Slide({required this.illustration, required this.title, required this.message});

  final String illustration;
  final String title;
  final String message;
}

const _slides = [
  _Slide(
    illustration: 'assets/illustrations/intro_photo.webp',
    title: 'Kiyimlaringizni suratga oling',
    message: 'Lookly ularni o‘zi taniydi va garderobingizga qo‘shadi.',
  ),
  _Slide(
    illustration: 'assets/illustrations/intro_outfit.webp',
    title: 'Har kuni tayyor obraz',
    message: 'Ob-havo va vaziyatga qarab garderobingizdan obraz tanlaymiz.',
  ),
  _Slide(
    illustration: 'assets/illustrations/intro_stylist.webp',
    title: 'Stilistdan so‘rang',
    message: 'Shaxsiy AI stilist savollaringizga garderobingiz asosida javob beradi.',
  ),
];

/// Three slides on the first launch of an install, before sign-in
/// (IntroGate). Skipping or finishing them leads to sign-in and they are
/// not shown again.
class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});

  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _pages = PageController();
  int _page = 0;

  bool get _last => _page == _slides.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _finish() => ref.read(introGateProvider).complete();

  void _next() {
    if (_last) {
      _finish();
      return;
    }
    final duration = AtlasMotion.of(context, AtlasMotion.normal);
    if (duration == Duration.zero) {
      _pages.jumpToPage(_page + 1);
    } else {
      _pages.nextPage(duration: duration, curve: AtlasMotion.curve);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: IllustratedPage.backgroundOf(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The pictures run the full width (as in the mockups); the rest keeps the margins.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
              child: SizedBox(
                height: 48,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _last
                      ? null
                      : TextButton(
                          key: const Key('intro.skip'),
                          onPressed: _finish,
                          style: TextButton.styleFrom(foregroundColor: context.palette.textSecondary),
                          child: const Text('O‘tkazib yuborish'),
                        ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (page) => setState(() => _page = page),
                children: [for (final slide in _slides) _SlideView(slide)],
              ),
            ),
            const SizedBox(height: AtlasSpacing.md),
            _Dots(count: _slides.length, current: _page),
            const SizedBox(height: AtlasSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
              child: LooklyPillButton(
                key: const Key('intro.next'),
                label: _last ? 'Boshlash' : 'Keyingisi',
                expand: true,
                onPressed: _next,
              ),
            ),
            const SizedBox(height: AtlasSpacing.md),
          ],
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView(this.slide);

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    // With large text the words can run past the slide's area: it scrolls,
    // and its edges fade (over empty room when everything fits), so cut
    // words show that there is more instead of looking lost.
    return LayoutBuilder(
      builder: (context, constraints) => FadedEdges(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.md),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: math.max(0, constraints.maxHeight - 2 * AtlasSpacing.md)),
            child: Center(
              child: IllustrationBlock(
                illustration: slide.illustration,
                title: slide.title,
                message: slide.message,
                textInset: AtlasSpacing.screen,
                width: constraints.maxWidth,
                // The full width, and at most 55% of the slide's height.
                pictureHeight: math.min(constraints.maxHeight * 0.55, constraints.maxWidth / Illustration.aspectRatio),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which slide is shown: the current one is a wider pill.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${current + 1} / $count',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: AtlasMotion.of(context, AtlasMotion.normal),
                curve: AtlasMotion.curve,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: i == current ? 28 : 10,
                height: 10,
                decoration: BoxDecoration(
                  color: i == current ? context.palette.accent : context.palette.accentSoft,
                  borderRadius: BorderRadius.circular(AtlasRadii.pill),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
