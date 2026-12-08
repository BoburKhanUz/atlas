import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'presentation/home_controller.dart';

/// The phone's local time for Home's date and greeting (a test sets it).
final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Home's decisions while it is open: when to ask for today's outfit and
/// when to refresh the weather.
final homeControllerProvider = NotifierProvider.autoDispose<HomeController, void>(HomeController.new);
