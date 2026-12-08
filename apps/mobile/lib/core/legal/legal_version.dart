import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_failure.dart';
import 'providers.dart';

/// The version of the current privacy policy and terms of use: the one a
/// user accepts (at registration or on the consent screen). It is the
/// version of the texts behind the screen's links; texts that failed to load
/// are loaded again first. Throws what the load threw.
Future<String> currentLegalVersion(Ref ref) async {
  if (ref.read(legalDocumentsProvider).hasError) ref.invalidate(legalDocumentsProvider);
  return (await ref.read(legalDocumentsProvider.future)).version;
}

/// Whether [failure] is the server refusing the accepted version: the texts
/// changed again after they were loaded.
bool legalTextsChanged(ApiFailure failure) =>
    failure is ApiHttpFailure && failure.fieldErrors.any((e) => e.path == 'acceptedLegalVersion');

/// The consent resets after an acceptance failed with [failure]. When the
/// texts changed again, the loaded ones are dropped (the open screen loads
/// the new texts) and the count goes up from [resets], so the screen unticks
/// its consent box and the new texts are accepted; otherwise [resets].
int consentResetsAfter(Ref ref, ApiFailure failure, int resets) {
  if (!legalTextsChanged(failure)) return resets;
  ref.invalidate(legalDocumentsProvider);
  return resets + 1;
}
