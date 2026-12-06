/// What the server says about this app (`GET /api/v1/app/version`,
/// docs/plan/P0-app-policy.md): the oldest version it serves, the released
/// version it offers, the store link and the maintenance mode.
///
/// A server without the P0 policy answers only the minimum; every other
/// field is then absent and reads as "nothing to offer, no maintenance".
class AppPolicy {
  const AppPolicy({
    this.minimumVersion,
    this.latestVersion,
    this.releaseNotes,
    this.storeUrl,
    this.maintenance = AppMaintenanceState.off,
  });

  /// The oldest version served to this app (x.y.z), or null: none refused.
  final String? minimumVersion;

  /// The released version (x.y.z), set only when this platform's release is
  /// out; an older app may offer the optional update.
  final String? latestVersion;

  /// The released version's notes, as the owner wrote them.
  final String? releaseNotes;

  /// This platform's store page, as the owner set it in the admin panel.
  final Uri? storeUrl;

  final AppMaintenanceState maintenance;
}

/// The maintenance mode as the server reports it.
class AppMaintenanceState {
  const AppMaintenanceState({required this.active, this.message, this.endsAt});

  static const off = AppMaintenanceState(active: false);

  /// In force now: mobile requests are answered 503 MAINTENANCE.
  final bool active;

  /// The owner's message for the maintenance screen.
  final String? message;

  /// The expected end (UTC); null: it lasts until it is turned off.
  final DateTime? endsAt;
}
