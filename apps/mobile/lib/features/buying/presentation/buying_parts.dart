import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_bottom_bar.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/signed_image.dart';
import '../domain/purchase_check.dart';

/// Text above this size stands under, not beside, what it goes with.
bool largeText(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13;

/// A page of the buying check: its [top] bar, its scrolling content and the
/// actions pinned at the bottom.
class BuyingPage extends StatelessWidget {
  const BuyingPage({super.key, required this.top, required this.gap, required this.children, this.actions = const []});

  final Widget top;

  /// Between the top bar and the content.
  final double gap;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SafeArea(bottom: false, child: top),
        Expanded(
          child: SafeArea(
            top: false,
            bottom: actions.isEmpty,
            child: SingleChildScrollView(
              // The bar's 48 pt targets reach 2 pt under its buttons.
              padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, gap - 2, AtlasSpacing.screen, AtlasSpacing.lg),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
        if (actions.isNotEmpty)
          LooklyBottomBar(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: AtlasSpacing.xs), a],
              ],
            ),
          ),
      ],
    ),
  );
}

/// A full-width button; a long word never breaks at large text.
class BuyingButton extends StatelessWidget {
  const BuyingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.filled = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final LucideGlyph? glyph;
  final bool filled;
  final bool loading;

  @override
  Widget build(BuildContext context) => PillWholeWords(
    label: label,
    child: LooklyPillButton(
      label: label,
      glyph: glyph,
      filled: filled,
      expand: true,
      loading: loading,
      onPressed: onPressed,
    ),
  );
}

/// The page's title.
class BuyingTitle extends StatelessWidget {
  const BuyingTitle(this.text, {super.key, this.size = 22});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => FittedTitle(
    text,
    style: Theme.of(context).textTheme.headlineMedium
        ?.copyWith(fontSize: size, height: 1.2, letterSpacing: -0.02 * size),
  );
}

/// A section's title.
class BuyingHeading extends StatelessWidget {
  const BuyingHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 17, height: 1.3)),
  );
}

/// Grey running text.
class BuyingText extends StatelessWidget {
  const BuyingText(this.text, {super.key, this.size = 15, this.color, this.align});
  final String text;
  final double size;
  final Color? color;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: size, height: 1.45, color: color ?? context.palette.textSecondary),
  );
}

/// The light ground garment pictures stand on.
class GarmentGround extends StatelessWidget {
  const GarmentGround({
    super.key,
    required this.child,
    required this.radius,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(AtlasSpacing.xs),
  });

  final Widget child;
  final double radius;
  final double? width;
  final double? height;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    padding: padding,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: context.palette.cutout, borderRadius: BorderRadius.circular(radius)),
    child: CutoutStage(child: child),
  );
}

/// A stored garment picture, whole; the shirt sign for an item without one.
class GarmentPicture extends StatelessWidget {
  const GarmentPicture(this.image, {super.key, this.onExpired, this.semanticLabel});
  final SignedImageRef? image;
  final VoidCallback? onExpired;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => switch (image) {
    final image? => SignedImage(image: image, fit: BoxFit.contain, onExpired: onExpired, semanticLabel: semanticLabel),
    null => Center(child: LucideIcon(LucideGlyph.shirt, size: 32, color: context.palette.chevron)),
  };
}

/// The photo on the phone, while the server has none to show.
class LocalPhoto extends StatelessWidget {
  const LocalPhoto(this.bytes, {super.key});
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    int? pixels(double side) => side.isFinite && side > 0 ? (side * ratio).ceil() : null;
    return LayoutBuilder(
      builder: (context, box) => Image(
        // A camera photo is many times larger than it is shown.
        image: ResizeImage(
          MemoryImage(bytes),
          width: pixels(box.maxWidth) ?? 1080,
          height: pixels(box.maxHeight),
          policy: ResizeImagePolicy.fit,
        ),
        fit: BoxFit.contain,
        gaplessPlayback: true,
        semanticLabel: context.l10n.buyingPhoto,
        // Some camera formats cannot be shown before they are prepared.
        errorBuilder: (_, _, _) => const GarmentPicture(null),
      ),
    );
  }
}

/// How many checks are left today, under the buttons that use one.
class ChecksLeft extends StatelessWidget {
  const ChecksLeft(this.left, {super.key});
  final int left;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AtlasSpacing.xs),
    child: BuyingText(
      left == 0 ? context.l10n.buyingNoneLeft : context.l10n.buyingLeft(left),
      size: 13,
      align: TextAlign.center,
    ),
  );
}

/// The big photo and what is being done with it: while it is sent
/// ([sending]) and while the server analyses it.
List<Widget> waitingContent(BuildContext context, {required Widget photo, required bool sending}) {
  final l = context.l10n;
  return [
    BigPhoto(photo),
    const SizedBox(height: 20),
    BuyingTitle(l.buyingWaitTitle),
    const SizedBox(height: 10),
    Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Step(sending ? l.buyingStepSending : l.buyingStepSent, sending ? _StepState.now : _StepState.done),
          _Step(l.buyingStepRecognise, sending ? _StepState.later : _StepState.now),
          _Step(l.buyingStepOutfits, _StepState.later),
        ],
      ),
    ),
  ];
}

/// The checked garment's photo across the page.
class BigPhoto extends StatelessWidget {
  const BigPhoto(this.photo, {super.key});
  final Widget photo;

  @override
  Widget build(BuildContext context) => GarmentGround(
    // At large text the words under it need the room more.
    height: largeText(context) ? 240 : 380,
    radius: 28,
    padding: const EdgeInsets.all(28),
    child: photo,
  );
}

enum _StepState { done, now, later }

class _Step extends StatelessWidget {
  const _Step(this.label, this.state);
  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          switch (state) {
            _StepState.done => LucideIcon(LucideGlyph.circleCheck, size: 22, color: p.success),
            _StepState.now => Turning(size: 22, color: p.accent),
            _StepState.later => LucideIcon(LucideGlyph.circle, size: 22, color: p.chevron),
          },
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 15,
                height: 1.35,
                fontWeight: state == _StepState.now ? FontWeight.w700 : FontWeight.w600,
                color: state == _StepState.later ? p.textSecondary : p.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The turning circle of work under way; still when the phone asks for less
/// motion.
class Turning extends StatefulWidget {
  const Turning({super.key, required this.size, required this.color, this.stroke = 2});
  final double size;
  final Color color;
  final double stroke;

  @override
  State<Turning> createState() => _TurningState();
}

class _TurningState extends State<Turning> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AtlasMotion.enabled(context)) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turn,
    child: LucideIcon(LucideGlyph.loaderCircle, size: widget.size, color: widget.color, stroke: widget.stroke),
  );
}

/// A verdict's colours: of its words and of its ground.
(Color, Color) verdictColors(BuildContext context, VerdictLevel level) {
  final p = context.palette;
  return switch (level) {
    VerdictLevel.worthIt => (p.success, p.successSoft),
    VerdictLevel.think => (p.warning, p.warningSoft),
    VerdictLevel.skip => (p.error, p.errorSoft),
  };
}
