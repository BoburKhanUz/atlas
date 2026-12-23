import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../l10n/l10n.dart';
import 'faded_edges.dart';
import 'fitted_title.dart';

/// Text the app draws over an illustration where the owner's picture has
/// an empty place for it ("+18°" in a weather pill, a question in a chat
/// bubble), so it follows the app's language. [area] is the place as
/// fractions of the picture (left, top, width, height).
@immutable
class IllustrationLabel {
  const IllustrationLabel(this.text, this.area);

  final String text;
  final Rect area;
}

/// One of the owner's illustrations (4:3, assets/illustrations) with its
/// labels, scaled together. Decorative: screen readers skip it.
class Illustration extends StatelessWidget {
  const Illustration({super.key, required this.asset});

  final String asset;

  static const aspectRatio = 1448 / 1086;

  /// The words each picture has an empty place for. They go with the
  /// picture, so no screen can show it with an empty pill or bubble.
  static Map<String, List<IllustrationLabel>> labelsIn(AppLocalizations l) => {
    // The weather pill beside the sun.
    'assets/illustrations/intro_outfit.webp': const [
      IllustrationLabel('+18°', Rect.fromLTWH(0.68, 0.106, 0.135, 0.115)),
    ],
    // The question bubble beside the avatar.
    'assets/illustrations/intro_stylist.webp': [
      IllustrationLabel(l.illustrationWeddingQuestion, const Rect.fromLTWH(0.376, 0.152, 0.37, 0.092)),
    ],
  };

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IllustrationTile(
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(asset, fit: BoxFit.contain),
                for (final label in labelsIn(context.l10n)[asset] ?? const <IllustrationLabel>[])
                  Positioned(
                    left: label.area.left * box.maxWidth,
                    top: label.area.top * box.maxHeight,
                    width: label.area.width * box.maxWidth,
                    height: label.area.height * box.maxHeight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        label.text,
                        // Part of the picture: it scales with it, not with the text size.
                        textScaler: TextScaler.noScaling,
                        maxLines: 1,
                        // On the picture's own light pill or bubble: the
                        // light look's ink in both looks, like the picture.
                        style: AtlasType.title.copyWith(
                          color: AtlasColors.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 64,
                        ),
                      ),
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

/// One of the owner's illustrations as it stands on the page. They are
/// painted on white, which melts into a light page; on a dark one the white
/// is kept as a rounded picture card, like the light photo tiles, rather than
/// a hard-edged rectangle.
class IllustrationTile extends StatelessWidget {
  const IllustrationTile({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!context.palette.isDark) return child;
    return ClipRRect(borderRadius: AtlasCards.shape, child: child);
  }
}

/// The picture, a large centred title and the line under it: the middle
/// of a page built around an illustration (the update screen, each intro
/// slide). On a short screen or with large text the picture shrinks first.
class IllustrationBlock extends StatelessWidget {
  const IllustrationBlock({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    required this.pictureHeight,
    required this.width,
    this.illustrationKey,
    this.textInset = 0,
  });

  final String illustration;
  final Key? illustrationKey;
  final String title;
  final String message;
  final double pictureHeight;

  /// The block's width: the title is fitted to it (less [textInset]).
  final double width;

  /// Side margin of the title and the line, for a block whose picture runs
  /// the full width of the screen (the intro slides).
  final double textInset;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: pictureHeight,
          child: Center(
            child: Illustration(key: illustrationKey, asset: illustration),
          ),
        ),
        const SizedBox(height: AtlasSpacing.lg),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: textInset),
          child: _texts(context),
        ),
      ],
    );
  }

  Widget _texts(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // A long word ("Kiyimlaringizni") shrinks the type rather than
        // breaking on a small phone with large text.
        FittedTitle(
          title,
          width: math.max(0, width - 2 * textInset),
          textAlign: TextAlign.center,
          style: (text.headlineMedium ?? AtlasType.headline).copyWith(
            color: context.palette.ink,
            fontWeight: FontWeight.w800,
            fontSize: 30,
            height: 1.15,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: AtlasSpacing.sm),
        Text(
          message,
          textAlign: TextAlign.center,
          style: (text.bodyLarge ?? AtlasType.body).copyWith(
            color: context.palette.textSecondary,
            fontSize: 17,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  /// The picture's height on a screen of [size]: at most 40% of the height,
  /// and no wider than the screen allows (4:3 pictures).
  static double pictureHeightFor(Size size) =>
      math.min(size.height * 0.4, (size.width - 2 * AtlasSpacing.screen) / Illustration.aspectRatio);
}

/// A full-screen page built around one illustration (the update screen):
/// the block in the middle and the actions under it. The illustrations'
/// own background is near-white, so the page is white. The page scrolls
/// before anything is clipped.
class IllustratedPage extends StatelessWidget {
  const IllustratedPage({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    this.illustrationKey,
    this.bottom = const [],
  });

  final String illustration;
  final Key? illustrationKey;
  final String title;
  final String message;

  /// The actions right under the text, in order.
  final List<Widget> bottom;

  /// The page's colour: the card colour of the palette in use.
  static Color backgroundOf(BuildContext context) => context.palette.surface;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundOf(context),
      body: SafeArea(
        child: LayoutBuilder(
          // On a small phone with large text the page scrolls: its edges fade
          // (with room for the fade), so the button below is seen to be there.
          builder: (context, constraints) => FadedEdges(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.md),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, constraints.maxHeight - 2 * AtlasSpacing.md)),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      IllustrationBlock(
                        illustration: illustration,
                        illustrationKey: illustrationKey,
                        title: title,
                        message: message,
                        pictureHeight: IllustrationBlock.pictureHeightFor(constraints.biggest),
                        width: constraints.maxWidth - 2 * AtlasSpacing.screen,
                      ),
                      const SizedBox(height: AtlasSpacing.xl),
                      ...bottom,
                      const Spacer(flex: 2),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
