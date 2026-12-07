import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import 'data/password_reset_repository.dart';
import 'presentation/forgot_password_controller.dart';
import 'presentation/login_controller.dart';
import 'presentation/register_controller.dart';

final passwordResetRepositoryProvider = Provider<PasswordResetRepository>(
  (ref) => PasswordResetRepository(ref.watch(atlasApiClientProvider)),
);

/// The clock for the birth date rules (tests use a fixed one).
final birthDateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final loginControllerProvider = NotifierProvider.autoDispose<LoginController, LoginState>(LoginController.new);

final registerControllerProvider = NotifierProvider.autoDispose<RegisterController, RegisterState>(
  RegisterController.new,
);

final forgotPasswordControllerProvider = NotifierProvider.autoDispose<ForgotPasswordController, ForgotPasswordState>(
  ForgotPasswordController.new,
);
