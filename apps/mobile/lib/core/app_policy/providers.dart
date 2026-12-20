import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'app_policy.dart';
import 'app_policy_repository.dart';
import 'feature_switches.dart';

final appPolicyRepositoryProvider = Provider<AppPolicyRepository>(
  (ref) => AppPolicyRepository(
    ref.watch(atlasApiClientProvider),
    onAnswer: (policy) {
      if (ref.mounted) ref.read(featureSwitchesProvider.notifier).apply(policy.features);
    },
  ),
);

/// The sections switched on (P1.4); see [FeatureSwitches].
final featureSwitchesProvider = NotifierProvider<FeatureSwitches, AppFeatures>(FeatureSwitches.new);

/// Whether the phone sign-in is the first sign-in screen (R3): while the
/// owner's switch "SMS orqali kirish" is on. The router's signed-out home and
/// the e-mail sign-in's back button both follow this one rule.
final phoneSignInFirstProvider = Provider<bool>((ref) => ref.watch(featureSwitchesProvider.select((f) => f.smsSignIn)));

/// The clock behind [FeatureSwitches.recheckEvery]; tests replace it.
final featureSwitchesClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
