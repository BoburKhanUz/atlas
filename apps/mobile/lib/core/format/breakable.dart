/// [email] with a place to break after each `@` and `.` (a zero-width
/// space), so a long address wraps between its parts on a narrow phone or
/// at large text instead of running out of its line. Screen readers are
/// given the address itself.
String breakableEmail(String email) => email.replaceAllMapped(RegExp('[@.]'), (m) => '${m[0]}\u200B');
