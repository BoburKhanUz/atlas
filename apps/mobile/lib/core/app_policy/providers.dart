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

/// Whether the server has said what is on; see [FeatureCheck].
final featureCheckProvider = NotifierProvider<FeatureCheck, FeatureCheckState>(FeatureCheck.new);

/// The clock behind [FeatureSwitches.recheckEvery]; tests replace it.
final featureSwitchesClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
