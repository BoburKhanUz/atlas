import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contact_code/contact_channel.dart';
import '../../core/contact_code/contact_code_flow.dart';
import '../../core/network/providers.dart';
import '../../core/session/providers.dart';
import 'data/account_protection_repository.dart';
import 'data/account_repository.dart';
import 'data/color_profile_repository.dart';
import 'data/contact_link_repository.dart';
import 'data/telegram_link_attempt.dart';
import 'data/telegram_link_repository.dart';
import 'presentation/color_profile_controller.dart';
import 'presentation/contact_link_flow.dart';
import 'presentation/delete_account_controller.dart';
import 'presentation/method_proof_flow.dart';
import 'presentation/profile_controller.dart';
import 'presentation/profile_edit_controller.dart';
import 'presentation/selfie_analysis_controller.dart';
import 'presentation/telegram_link_controller.dart';
import 'presentation/telegram_link_flow.dart';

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

final contactLinkRepositoryProvider = Provider<ContactLinkRepository>(
  (ref) => ContactLinkRepository(ref.watch(atlasApiClientProvider)),
);

/// Linking or changing the phone number or the e-mail address: lives while
/// its two screens do, so each visit starts afresh.
final contactLinkFlowProvider = NotifierProvider.autoDispose.family<ContactLinkFlow, ContactCodeState, ContactChannel>(
  ContactLinkFlow.new,
);

final accountProtectionRepositoryProvider = Provider<AccountProtectionRepository>(
  (ref) => AccountProtectionRepository(ref.watch(atlasApiClientProvider)),
);

/// The change of a way to sign in that waits for a proof (AP).
final methodProofGateProvider = NotifierProvider<MethodProofGate, Completer<bool>?>(MethodProofGate.new);

/// The proof's code, by SMS or e-mail: lives while its page does.
final methodProofFlowProvider = NotifierProvider.autoDispose.family<MethodProofFlow, ContactCodeState, ContactChannel>(
  MethodProofFlow.new,
);

final telegramLinkRepositoryProvider = Provider<TelegramLinkRepository>(
  (ref) => TelegramLinkRepository(ref.watch(atlasApiClientProvider)),
);

final telegramLinkAttemptStoreProvider = Provider<TelegramLinkAttemptStore>(
  (ref) => TelegramLinkAttemptStore(ref.watch(secureKeyValueStoreProvider)),
);

/// The user's linked Telegram account and what the bot sends to it (rebuilt
/// per user).
final telegramLinkProvider = NotifierProvider<TelegramLinkController, TelegramLinkState>(TelegramLinkController.new);

/// Linking one. It lives as long as the app: the attempt goes on while its
/// page is not on screen.
final telegramLinkFlowProvider = NotifierProvider<TelegramLinkFlow, TelegramLinkFlowState>(TelegramLinkFlow.new);
