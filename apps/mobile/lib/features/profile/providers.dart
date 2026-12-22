import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import '../../core/phone/phone_code_flow.dart';
import 'data/account_repository.dart';
import 'data/color_profile_repository.dart';
import 'data/password_change_repository.dart';
import 'data/phone_link_repository.dart';
import 'presentation/color_profile_controller.dart';
import 'presentation/delete_account_controller.dart';
import 'presentation/password_change_controller.dart';
import 'presentation/phone_link_flow.dart';
import 'presentation/profile_controller.dart';
import 'presentation/profile_edit_controller.dart';
import 'presentation/selfie_analysis_controller.dart';

final colorProfileRepositoryProvider = Provider<ColorProfileRepository>(
  (ref) => ColorProfileRepository(ref.watch(atlasApiClientProvider)),
);
final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(ref.watch(atlasApiClientProvider)),
);

/// The signed-in user's profile (rebuilt per user).
final profileProvider = NotifierProvider<ProfileController, ProfileViewState>(ProfileController.new);

final profileEditControllerProvider = NotifierProvider.autoDispose<ProfileEditController, ProfileEditState>(
  ProfileEditController.new,
);

/// The server's current colour profile (rebuilt per user).
final colorProfileProvider = NotifierProvider<ColorProfileController, ColorProfileViewState>(
  ColorProfileController.new,
);

/// One selfie analysis flow (the bytes live only in this controller and die
/// with its screen).
final selfieAnalysisControllerProvider = NotifierProvider.autoDispose<SelfieAnalysisController, SelfieAnalysisState>(
  SelfieAnalysisController.new,
);

final deleteAccountControllerProvider = NotifierProvider.autoDispose<DeleteAccountController, DeleteAccountState>(
  DeleteAccountController.new,
);

final phoneLinkRepositoryProvider = Provider<PhoneLinkRepository>(
  (ref) => PhoneLinkRepository(ref.watch(atlasApiClientProvider)),
);

/// Linking a phone number: lives while its two screens do, so each visit
/// starts afresh.
final phoneLinkFlowProvider = NotifierProvider.autoDispose<PhoneLinkFlow, PhoneCodeState>(PhoneLinkFlow.new);

final passwordChangeRepositoryProvider = Provider<PasswordChangeRepository>(
  (ref) => PasswordChangeRepository(ref.watch(atlasApiClientProvider)),
);

/// Changing the password: lives while its screen does, so each visit starts
/// afresh.
final passwordChangeControllerProvider = NotifierProvider.autoDispose<PasswordChangeController, PasswordChangeState>(
  PasswordChangeController.new,
);
