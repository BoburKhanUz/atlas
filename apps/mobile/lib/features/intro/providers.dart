import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/providers.dart';
import 'intro_gate.dart';

final introGateProvider = Provider<IntroGate>((ref) {
  final gate = IntroGate(store: ref.watch(secureKeyValueStoreProvider), session: ref.watch(sessionControllerProvider));
  ref.onDispose(gate.dispose);
  return gate;
});
