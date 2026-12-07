import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(atlasApiClientProvider)),
);
