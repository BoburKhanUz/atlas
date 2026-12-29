import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_policy.dart';
import 'feature_switches.dart';
import 'providers.dart';

/// Wraps a screen of [feature] (P1.4). While that section is switched off
/// and the screen is showing, the section is asked about again at once and
/// then every [FeatureSwitches.recheckEvery] (the recheck is throttled), so
/// it comes back without the user doing anything. Nothing is asked while it
/// is on, while the screen is a tab in the background or under another page
/// (ticker mode off), nor while the app is not in front. The timer belongs
/// to the screen: it stops when the screen goes.
class FeatureRecheck extends ConsumerStatefulWidget {
  const FeatureRecheck({super.key, required this.feature, required this.child});

  final AppFeature feature;
  final Widget child;

  @override
  ConsumerState<FeatureRecheck> createState() => _FeatureRecheckState();
}

class _FeatureRecheckState extends ConsumerState<FeatureRecheck> with WidgetsBindingObserver {
  ProviderSubscription<bool>? _switch;
  Timer? _every;
  bool _off = false;

  /// Set from the ticker mode, so nothing runs before the first
  /// [didChangeDependencies].
  bool _shown = false;

  /// The app is in front (resumed; unknown counts as in front).
  bool _inFront = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _inFront = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inFront = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didUpdateWidget(FeatureRecheck old) {
    super.didUpdateWidget(old);
    if (old.feature == widget.feature) return;
    _switch?.close();
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  void _listen() {
    _switch = ref.listenManual(featureSwitchesProvider.select((f) => f.isOn(widget.feature)), (_, on) {
      _off = !on;
      _sync();
    }, fireImmediately: true);
  }

  void _sync() {
    final poll = _off && _shown && _inFront;
    if (poll == (_every != null)) return;
    if (!poll) {
      _every?.cancel();
      _every = null;
      return;
    }
    final switches = ref.read(featureSwitchesProvider.notifier);
    unawaited(switches.recheck(widget.feature));
    _every = Timer.periodic(FeatureSwitches.recheckEvery, (_) => unawaited(switches.recheck(widget.feature)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _every?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
