/// A wait as people say it: "45 soniya", "3 daqiqa", "2 soat" (rounded up,
/// so the user never comes back too early).
String waitText(Duration wait) {
  final seconds = wait.inSeconds + (wait.inMicroseconds % Duration.microsecondsPerSecond == 0 ? 0 : 1);
  if (seconds < 60) return '${seconds < 1 ? 1 : seconds} soniya';
  final minutes = (seconds + 59) ~/ 60;
  if (minutes < 60) return '$minutes daqiqa';
  return '${(minutes + 59) ~/ 60} soat';
}

/// "Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring." for a
/// RATE_LIMITED answer that said how long to wait.
String tooManyTriesText(Duration wait) => 'Juda ko‘p urinish. ${waitText(wait)}dan so‘ng qayta urinib ko‘ring.';

/// How long from [now] until [until]; zero when it has passed or there is
/// none (a resend countdown, a wait the server named).
Duration timeLeft(DateTime? until, DateTime now) {
  if (until == null) return Duration.zero;
  final left = until.difference(now);
  return left.isNegative ? Duration.zero : left;
}
