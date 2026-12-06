import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'app_policy_repository.dart';

final appPolicyRepositoryProvider = Provider<AppPolicyRepository>(
  (ref) => AppPolicyRepository(ref.watch(atlasApiClientProvider)),
);
