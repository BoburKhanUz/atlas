import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact_code/contact_channel.dart';
import '../../core/contact_code/contact_code_flow.dart';
import '../../core/network/providers.dart';
import '../../core/session/providers.dart';
import 'data/sign_in_code_repository.dart';
import 'data/telegram_attempt.dart';
import 'data/telegram_sign_in_repository.dart';
import 'presentation/demo_sign_in.dart';
import 'presentation/sign_in_closed_controller.dart';
import 'presentation/sign_in_flow.dart';
import 'presentation/telegram_proof_flow.dart';
import 'presentation/telegram_sign_in.dart';

final signInCodeRepositoryProvider = Provider<SignInCodeRepository>(
  (ref) => SignInCodeRepository(ref.watch(atlasApiClientProvider)),
);

/// Signing in by phone or by e-mail: the two screens of a way (the number or
/// the address, then the code) share its flow; it ends when both are left.
final signInFlowProvider = NotifierProvider.autoDispose.family<SignInFlow, ContactCodeState, ContactChannel>(
  SignInFlow.new,
);

final telegramSignInRepositoryProvider = Provider<TelegramSignInRepository>(
  (ref) => TelegramSignInRepository(ref.watch(atlasApiClientProvider)),
);

final telegramAttemptStoreProvider = Provider<TelegramAttemptStore>(
  (ref) => TelegramAttemptStore(ref.watch(secureKeyValueStoreProvider)),
);

/// Signing in through the Lookly Telegram bot. It lives as long as the app:
/// the attempt goes on while its page is not on screen.
final telegramSignInProvider = NotifierProvider<TelegramSignIn, TelegramSignInState>(TelegramSignIn.new);

/// The one SMS code of a Telegram sign-in whose number has an account; its
/// two steps share it.
final telegramProofFlowProvider = NotifierProvider.autoDispose<TelegramProofFlow, ContactCodeState>(
  TelegramProofFlow.new,
);

/// Asking the server again which ways to sign in it has, while none is known.
final signInClosedControllerProvider = NotifierProvider.autoDispose<SignInClosedController, SignInClosedState>(
  SignInClosedController.new,
);

/// The store reviewers' sign-in to a demo account (RV).
final demoSignInProvider = NotifierProvider.autoDispose<DemoSignIn, DemoSignInState>(DemoSignIn.new);
