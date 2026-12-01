import 'package:flutter/foundation.dart';

/// A store version, major.minor.patch, read by the server's rule
/// (apps/api/internal/appversion): parts 0–9999 without leading zeros; an
/// app version may carry a build number after `+` (0.1.0+1), which does
/// not count.
@immutable
class AppVersion {
  const AppVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  static final _pattern = RegExp(r'^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})(?:\+[0-9]{1,9})?$');

  /// The version in [value], or null when it is not one.
  static AppVersion? tryParse(String value) {
    final m = _pattern.firstMatch(value);
    if (m == null) return null;
    return AppVersion(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  bool isOlderThan(AppVersion other) {
    if (major != other.major) return major < other.major;
    if (minor != other.minor) return minor < other.minor;
    return patch < other.patch;
  }

  @override
  String toString() => '$major.$minor.$patch';

  @override
  bool operator ==(Object other) =>
      other is AppVersion && other.major == major && other.minor == minor && other.patch == patch;

  @override
  int get hashCode => Object.hash(major, minor, patch);
}
