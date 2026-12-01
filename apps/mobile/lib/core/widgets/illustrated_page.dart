import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// A full-screen page built around one of the owner's illustrations
/// (apps/mobile/design: the update screen, the intro slides): the picture,
/// a large centred title, a line under it, and the actions at the bottom.
///
/// The illustrations' own background is near-white, so the page is white.
/// On a short screen or with large text the picture shrinks first, and the
/// page scrolls before anything is clipped.
class IllustratedPage extends StatelessWidget {
  const IllustratedPage({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    this.illustrationKey,
    this.top,
    this.bottom = const [],
    this.pinBottom = true,
  });

  /// Asset path of the illustration (assets/illustrations/…).
  final String illustration;
  final Key? illustrationKey;
  final String title;
  final String message;

  /// Shown above the picture, at the end of the row (e.g. "skip").
  final Widget? top;

  /// The actions under the text, in order.
  final List<Widget> bottom;

  /// The actions at the foot of the screen (the intro slides); false keeps
  /// them right under the text, the page centred (the update screen).
  final bool pinBottom;

  static const background = Colors.white;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The picture takes at most 40% of the height (4:3 pictures).
            final pictureHeight = math.min(
              constraints.maxHeight * 0.4,
              (constraints.maxWidth - 2 * AtlasSpacing.screen) * 0.75,
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 48,
                        child: Align(alignment: Alignment.centerRight, child: top),
                      ),
                      const Spacer(),
                      SizedBox(
                        height: pictureHeight,
                        child: Image.asset(
                          illustration,
                          key: illustrationKey,
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.lg),
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: (text.headlineMedium ?? AtlasType.headline).copyWith(
                            color: AtlasColors.ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 30,
                            height: 1.15,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.sm),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: (text.bodyLarge ?? AtlasType.body).copyWith(
                          color: AtlasColors.textSecondary,
                          fontSize: 17,
                          height: 1.45,
                        ),
                      ),
                      if (pinBottom) const Spacer(flex: 2) else const SizedBox(height: AtlasSpacing.xl),
                      ...bottom,
                      if (pinBottom) const SizedBox(height: AtlasSpacing.md) else const Spacer(flex: 2),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
