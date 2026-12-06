import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/widgets/illustrated_page.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../providers.dart';

/// One intro slide: the owner's illustration and its words (apps/mobile/
/// design/m5-intro-*.jpg).
@immutable
class _Slide {
  const _Slide({required this.illustration, required this.title, required this.message, this.labels = const []});

  final String illustration;
  final String title;
  final String message;
  final List<IllustrationLabel> labels;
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
    // The empty weather pill beside the sun.
    labels: [IllustrationLabel('+18°', Rect.fromLTWH(0.68, 0.106, 0.135, 0.115))],
  ),
  _Slide(
    illustration: 'assets/illustrations/intro_stylist.webp',
    title: 'Stilistdan so‘rang',
    message: 'Shaxsiy AI stilist savollaringizga garderobingiz asosida javob beradi.',
    // The empty question bubble beside the avatar.
    labels: [IllustrationLabel('To‘yga nima kiyay?', Rect.fromLTWH(0.376, 0.152, 0.37, 0.092))],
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
      backgroundColor: IllustratedPage.background,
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
                          style: TextButton.styleFrom(foregroundColor: AtlasColors.textSecondary),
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
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: IllustrationBlock(
              illustration: slide.illustration,
              labels: slide.labels,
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
                  color: i == current ? AtlasColors.accent : AtlasColors.accentSoft,
                  borderRadius: BorderRadius.circular(AtlasRadii.pill),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
