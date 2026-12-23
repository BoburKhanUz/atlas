import '../l10n/l10n.dart';

/// A wait as people say it: "45 soniya", "3 daqiqa", "2 soat" (rounded up,
/// so the user never comes back too early).
String waitText(Duration wait) {
  final seconds = wait.inSeconds + (wait.inMicroseconds % Duration.microsecondsPerSecond == 0 ? 0 : 1);
  final l = AppStrings.current;
  if (seconds < 60) return l.waitSeconds(seconds < 1 ? 1 : seconds);
  final minutes = (seconds + 59) ~/ 60;
  if (minutes < 60) return l.waitMinutes(minutes);
  return l.waitHours((minutes + 59) ~/ 60);
}

/// "Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring." for a
/// RATE_LIMITED answer that said how long to wait.
String tooManyTriesText(Duration wait) => AppStrings.current.tooManyTries(waitText(wait));

/// How long from [now] until [until]; zero when it has passed or there is
/// none (a resend countdown, a wait the server named).
Duration timeLeft(DateTime? until, DateTime now) {
  if (until == null) return Duration.zero;
  final left = until.difference(now);
  return left.isNegative ? Duration.zero : left;
}
