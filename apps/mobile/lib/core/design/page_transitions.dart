import 'package:material_ui/material_ui.dart';

/// The platform's page transition, or a plain cross-fade in its place when
/// the phone asks for reduced motion (`references/ui-checklist.md`): the new
/// page appears without sliding or zooming. The iPhone keeps its own
/// transition, as its swipe back from the edge lives in it.
final class ReducedMotionPageTransitionsBuilder extends PageTransitionsBuilder {
  const ReducedMotionPageTransitionsBuilder(this.platform);

  /// The transition used when motion is allowed.
  final PageTransitionsBuilder platform;

  @override
  Duration get transitionDuration => platform.transitionDuration;

  @override
  Duration get reverseTransitionDuration => platform.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return FadeTransition(opacity: animation, child: child);
    }
    return platform.buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}

/// The app's page transitions: the platform defaults, each falling back to
/// a cross-fade under reduced motion except on Apple platforms.
final atlasPageTransitions = PageTransitionsTheme(
  builders: {
    for (final MapEntry(:key, :value) in const PageTransitionsTheme().builders.entries)
      key: key == TargetPlatform.iOS || key == TargetPlatform.macOS
          ? value
          : ReducedMotionPageTransitionsBuilder(value),
  },
);
