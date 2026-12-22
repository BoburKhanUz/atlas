import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import '../../core/phone/phone_code_flow.dart';
import 'data/email_code_repository.dart';
import 'data/phone_sign_in_repository.dart';
import 'presentation/forgot_password_controller.dart';
import 'presentation/login_controller.dart';
import 'presentation/phone_sign_in_flow.dart';
import 'presentation/register_controller.dart';

final emailCodeRepositoryProvider = Provider<EmailCodeRepository>(
  (ref) => EmailCodeRepository(ref.watch(atlasApiClientProvider)),
);

/// The clock the e-mail code's resend countdown is measured with (tests use
/// a fixed one).
final emailCodeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final phoneSignInRepositoryProvider = Provider<PhoneSignInRepository>(
  (ref) => PhoneSignInRepository(ref.watch(atlasApiClientProvider)),
);

/// The phone sign-in's two screens share it; it ends when both are left.
final phoneSignInFlowProvider = NotifierProvider.autoDispose<PhoneSignInFlow, PhoneCodeState>(PhoneSignInFlow.new);

final loginControllerProvider = NotifierProvider.autoDispose<LoginController, LoginState>(LoginController.new);

/// Registration's form and, with the e-mail code on, its code screen above
/// it share it; it ends when both are left.
final registerControllerProvider = NotifierProvider.autoDispose<RegisterController, RegisterState>(
  RegisterController.new,
);

/// The password reset's two screens (the address, then the code and the new
/// password) share it; it ends when both are left.
final forgotPasswordControllerProvider = NotifierProvider.autoDispose<ForgotPasswordController, ForgotPasswordState>(
  ForgotPasswordController.new,
);
