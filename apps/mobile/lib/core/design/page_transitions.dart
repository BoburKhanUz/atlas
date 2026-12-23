import 'package:material_ui/material_ui.dart';

/// The platform's page transition, or a plain cross-fade in its place when
/// the phone asks for reduced motion (`references/ui-checklist.md`): the new
/// page appears without sliding or zooming.
///
/// On the iPhone the back swipe from the screen edge lives inside the
/// platform transition, so under reduced motion that transition is still
/// built, but held still (the page neither slides in nor pushes the one below
/// aside) around a fade that follows the route: the swipe still pops the
/// page, which fades with the finger instead of sliding.
final class ReducedMotionPageTransitionsBuilder extends PageTransitionsBuilder {
  const ReducedMotionPageTransitionsBuilder(this.platform, {this.keepsBackSwipe = false});

  /// The transition used when motion is allowed.
  final PageTransitionsBuilder platform;

  /// The platform transition carries the edge back swipe (iOS, macOS).
  final bool keepsBackSwipe;

  static bool _reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  Duration get transitionDuration => platform.transitionDuration;

  @override
  Duration get reverseTransitionDuration => platform.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final delegated = platform.delegatedTransition;
    if (delegated == null) return null;
    // The page below does not move aside either.
    return (context, animation, secondaryAnimation, allowSnapshotting, child) =>
        _reduced(context) ? child : delegated(context, animation, secondaryAnimation, allowSnapshotting, child);
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_reduced(context)) return platform.buildTransitions(route, context, animation, secondaryAnimation, child);
    final faded = FadeTransition(opacity: animation, child: child);
    if (!keepsBackSwipe) return faded;
    return platform.buildTransitions(route, context, kAlwaysCompleteAnimation, kAlwaysDismissedAnimation, faded);
  }
}

/// The app's page transitions: the platform defaults, each a cross-fade
/// under reduced motion (the iPhone's keeping its back swipe).
final atlasPageTransitions = PageTransitionsTheme(
  builders: {
    for (final MapEntry(:key, :value) in const PageTransitionsTheme().builders.entries)
      key: ReducedMotionPageTransitionsBuilder(
        value,
        keepsBackSwipe: key == TargetPlatform.iOS || key == TargetPlatform.macOS,
      ),
  },
);
