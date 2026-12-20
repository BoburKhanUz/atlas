import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_failure.dart';
import '../../core/network/providers.dart';
import 'data/sizes_repository.dart';
import 'domain/size_person.dart';
import 'presentation/size_form_controller.dart';

final sizesRepositoryProvider = Provider<SizesRepository>((ref) => SizesRepository(ref.watch(atlasApiClientProvider)));

/// The size passport's people (self first, then oldest first), read afresh
/// on every opening of the passport. No automatic retry: the page shows a
/// failure at once with its own "Qayta urinish". A failure that is not an
/// [ApiFailure] is logged and reported (failureOf).
final sizePeopleProvider = FutureProvider.autoDispose<List<SizePerson>>((ref) async {
  final repository = ref.watch(sizesRepositoryProvider);
  try {
    return await repository.list();
  } catch (error, stack) {
    throw failureOf(error, stack);
  }
}, retry: (_, _) => null);

/// Adding a person (null) or changing one (their id); lives while the form
/// does.
final sizeFormProvider = NotifierProvider.autoDispose.family<SizeFormController, SizeFormState, String?>(
  SizeFormController.new,
);
