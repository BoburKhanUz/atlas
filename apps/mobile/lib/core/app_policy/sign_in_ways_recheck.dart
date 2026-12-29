import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_policy.dart';
import 'feature_switches.dart';
import 'providers.dart';

/// Wraps a screen that offers the ways to sign in (AU): the first steps of
/// the sign-in and "Kirish usullari". While a way is off, the server is asked
/// about it when the screen comes to the front and when the app does, at most
/// every [FeatureSwitches.recheckEvery]; there is no timer. So one failed
/// check or one refusal does not hide a way until the app is started again.
class SignInWaysRecheck extends ConsumerStatefulWidget {
  const SignInWaysRecheck({super.key, this.ways = FeatureSwitches.signInWays, required this.child});

  /// The ways the screen offers: nothing is asked while these are on.
  final List<AppFeature> ways;

  final Widget child;

  @override
  ConsumerState<SignInWaysRecheck> createState() => _SignInWaysRecheckState();
}

class _SignInWaysRecheckState extends ConsumerState<SignInWaysRecheck> with WidgetsBindingObserver {
  /// Not under another page (ticker mode on).
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown && !_shown) _ask();
    _shown = shown;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _shown) _ask();
  }

  void _ask() => unawaited(ref.read(featureSwitchesProvider.notifier).recheck(signIn: true, ways: widget.ways));

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
