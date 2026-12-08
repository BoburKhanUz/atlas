import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import '../../core/phone/phone_code_flow.dart';
import 'data/password_reset_repository.dart';
import 'data/phone_sign_in_repository.dart';
import 'presentation/forgot_password_controller.dart';
import 'presentation/login_controller.dart';
import 'presentation/phone_sign_in_flow.dart';
import 'presentation/register_controller.dart';

final passwordResetRepositoryProvider = Provider<PasswordResetRepository>(
  (ref) => PasswordResetRepository(ref.watch(atlasApiClientProvider)),
);

final phoneSignInRepositoryProvider = Provider<PhoneSignInRepository>(
  (ref) => PhoneSignInRepository(ref.watch(atlasApiClientProvider)),
);

/// The phone sign-in's two screens share it; it ends when both are left.
final phoneSignInFlowProvider = NotifierProvider.autoDispose<PhoneSignInFlow, PhoneCodeState>(PhoneSignInFlow.new);

/// The clock for the birth date rules (tests use a fixed one).
final birthDateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final loginControllerProvider = NotifierProvider.autoDispose<LoginController, LoginState>(LoginController.new);

final registerControllerProvider = NotifierProvider.autoDispose<RegisterController, RegisterState>(
  RegisterController.new,
);

final forgotPasswordControllerProvider = NotifierProvider.autoDispose<ForgotPasswordController, ForgotPasswordState>(
  ForgotPasswordController.new,
);
