import 'package:atlas_mobile/features/profile/domain/profile_counts.dart';
import 'package:flutter_test/flutter_test.dart';

/// Profile's numbers card: clothes, saved outfits and conversations. The
/// server lists at most 50 outfits and 50 conversations, so a full list may
/// hold more and reads "50+".
void main() {
  test('a number not known yet (loading or failed) reads as a dash', () {
    expect(const ProfileCount.unknown().text, '—');
  });

  test('a known number reads as itself, with a plus when there may be more', () {
    expect(const ProfileCount(12).text, '12');
    expect(const ProfileCount(0).text, '0');
    expect(const ProfileCount(20, more: true).text, '20+');
  });

  test('a list from the server: "50+" from exactly 50, the number below it', () {
    expect(ProfileCount.ofServerList(49).text, '49');
    expect(ProfileCount.ofServerList(50).text, '50+');
    expect(ProfileCount.ofServerList(0).text, '0');
  });
}
