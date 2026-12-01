import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The phone's local time for Home's date and greeting (a test sets it).
final homeClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
