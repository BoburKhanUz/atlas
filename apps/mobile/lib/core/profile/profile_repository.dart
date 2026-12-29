import 'package:atlas_api/atlas_api.dart' show ProfilePatchRequest, standardSerializers;

import '../network/api_client.dart';
import 'options.dart';
import 'profile_data.dart';

/// GET/PATCH /api/v1/profile, shared by onboarding (the answers) and the
/// profile (read and edit). Throws `ApiFailure`. PATCH is ONE request, never
/// retried automatically.
class ProfileRepository {
  ProfileRepository(this._client);
  final AtlasApiClient _client;

  /// The profile fields the contract exposes; values outside the app's
  /// vocabulary are dropped.
  Future<ProfileData> get() async {
    final r = await _client.call((api) => api.getProfileApi().getProfile());
    final p = r.preferences;
    Set<T> parse<T>(Iterable<String>? wires, T? Function(String) of) => {
      for (final w in wires ?? const <String>[]) ?of(w),
    };
    StyleOption? style(String w) => StyleOption.values.where((o) => o.wire == w).firstOrNull;
    ColorOption? color(String w) => ColorOption.values.where((o) => o.wire == w).firstOrNull;
    return ProfileData(
      email: r.user.email,
      emailVerified: r.user.emailVerified,
      phone: r.user.phone,
      name: r.user.name,
      preferredStyles: parse(p?.preferredStyles, style),
      dislikedStyles: parse(p?.dislikedStyles, style),
      favoriteColors: parse(p?.favoriteColors, color),
      dislikedColors: parse(p?.dislikedColors, color),
      createdAt: r.user.createdAt,
      birthDate: switch (r.user.birthDate) {
        final b? => DateTime(b.year, b.month, b.day),
        null => null,
      },
    );
  }

  /// Whether the account already has any style or colour preference, counting
  /// values the app does not know yet (the onboarding gate's question).
  Future<bool> hasStylePreferences() async {
    final response = await _client.call((api) => api.getProfileApi().getProfile());
    final p = response.preferences;
    if (p == null) return false;
    return p.preferredStyles.isNotEmpty ||
        p.dislikedStyles.isNotEmpty ||
        p.favoriteColors.isNotEmpty ||
        p.dislikedColors.isNotEmpty;
  }

  /// One PATCH with exactly [patch] (contract JSON). It is validated through
  /// the generated types: a value outside the contract throws an
  /// `ArgumentError` before anything is sent.
  Future<void> update(Map<String, Object?> patch) async {
    final ProfilePatchRequest request;
    try {
      request = standardSerializers.deserializeWith(ProfilePatchRequest.serializer, patch)!;
    } on Object catch (_, stack) {
      // The cause's text can quote the value, so only its place is kept.
      Error.throwWithStackTrace(ArgumentError('value outside the contract'), stack);
    }
    await _client.call((api) => api.getProfileApi().updateProfile(profilePatchRequest: request));
  }
}
