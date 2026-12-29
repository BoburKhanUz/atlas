import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import '../session/providers.dart';
import 'ai_consents_controller.dart';
import 'consent_gate.dart';
import 'legal_repository.dart';

final legalRepositoryProvider = Provider<LegalRepository>((ref) => LegalRepository(ref.watch(atlasApiClientProvider)));

final consentGateProvider = Provider<ConsentGate>((ref) {
  final gate = ConsentGate(
    session: ref.watch(sessionControllerProvider),
    standing: ref.watch(legalRepositoryProvider).standing,
    refusals: ref.watch(consentRefusalsProvider).stream,
  );
  ref.onDispose(gate.dispose);
  return gate;
});

/// The signed-in user's consents to AI processing and to the transfer abroad.
final aiConsentsProvider = NotifierProvider<AiConsentsController, AiConsentsState>(AiConsentsController.new);

/// The current legal documents, loaded while a screen that shows or accepts
/// them is open. No automatic retry: the screens offer one, and the
/// consent step must not wait on background attempts.
final legalDocumentsProvider = FutureProvider.autoDispose<LegalBundle>(
  (ref) => ref.watch(legalRepositoryProvider).get(),
  retry: (_, _) => null,
);
