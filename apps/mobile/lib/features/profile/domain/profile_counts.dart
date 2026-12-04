import 'package:flutter/foundation.dart';

/// One number of Profile's card: how many clothes, saved outfits or
/// conversations the user has.
@immutable
class ProfileCount {
  const ProfileCount(int this.value, {this.more = false});

  /// Not known yet: the list is loading or failed to load.
  const ProfileCount.unknown() : value = null, more = false;

  /// A list the server caps at [serverListCap]: a full one may hold more.
  factory ProfileCount.ofServerList(int length) => ProfileCount(length, more: length >= serverListCap);

  /// The most outfits and conversations the server lists.
  static const serverListCap = 50;

  final int? value;

  /// There may be more than [value].
  final bool more;

  /// "12", "50+", or a dash while not known.
  String get text => switch (value) {
    null => '—',
    final n => more ? '$n+' : '$n',
  };

  @override
  bool operator ==(Object other) => other is ProfileCount && other.value == value && other.more == more;

  @override
  int get hashCode => Object.hash(value, more);
}

/// Profile's three numbers.
@immutable
class ProfileCounts {
  const ProfileCounts({required this.clothes, required this.savedOutfits, required this.conversations});

  final ProfileCount clothes;
  final ProfileCount savedOutfits;
  final ProfileCount conversations;

  @override
  bool operator ==(Object other) =>
      other is ProfileCounts &&
      other.clothes == clothes &&
      other.savedOutfits == savedOutfits &&
      other.conversations == conversations;

  @override
  int get hashCode => Object.hash(clothes, savedOutfits, conversations);
}
