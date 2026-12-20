import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_failure.dart';
import '../../core/network/providers.dart';
import 'data/sizes_repository.dart';
import 'domain/size_passport.dart';
import 'presentation/size_form_controller.dart';

final sizesRepositoryProvider = Provider<SizesRepository>((ref) => SizesRepository(ref.watch(atlasApiClientProvider)));

/// The user's size passport (null when they have none), read afresh on
/// every opening. No automatic retry: the page shows a failure at once with
/// its own "Qayta urinish". A failure that is not an [ApiFailure] is logged
/// and reported (failureOf).
final sizePassportProvider = FutureProvider.autoDispose<SizePassport?>((ref) async {
  final repository = ref.watch(sizesRepositoryProvider);
  try {
    return await repository.get();
  } catch (error, stack) {
    throw failureOf(error, stack);
  }
}, retry: (_, _) => null);

/// Filling in or changing the passport; lives while the form does.
final sizeFormProvider = NotifierProvider.autoDispose<SizeFormController, SizeFormState>(SizeFormController.new);
