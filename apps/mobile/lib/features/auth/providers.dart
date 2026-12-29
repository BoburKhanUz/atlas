import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact_code/contact_channel.dart';
import '../../core/contact_code/contact_code_flow.dart';
import '../../core/network/providers.dart';
import 'data/sign_in_code_repository.dart';
import 'presentation/sign_in_closed_controller.dart';
import 'presentation/sign_in_flow.dart';

final signInCodeRepositoryProvider = Provider<SignInCodeRepository>(
  (ref) => SignInCodeRepository(ref.watch(atlasApiClientProvider)),
);

/// Signing in by phone or by e-mail: the two screens of a way (the number or
/// the address, then the code) share its flow; it ends when both are left.
final signInFlowProvider = NotifierProvider.autoDispose.family<SignInFlow, ContactCodeState, ContactChannel>(
  SignInFlow.new,
);

/// Asking the server again which ways to sign in it has, while none is known.
final signInClosedControllerProvider = NotifierProvider.autoDispose<SignInClosedController, SignInClosedState>(
  SignInClosedController.new,
);
