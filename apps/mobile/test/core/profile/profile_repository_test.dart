import 'package:atlas_mobile/core/profile/options.dart';
import 'package:atlas_mobile/core/profile/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/profile/profile_fixtures.dart';
import '../../support/fake_http.dart';

void main() {
  test('get maps the profile and drops values the app does not know', () async {
    final h = Harness([
      JsonReply(200, profileJson(preferredStyles: ['casual', 'future-style'], favoriteColors: ['navy', 'ultraviolet'])),
    ], token: 't');
    final p = await ProfileRepository(h.client).get();
    expect(p.email, 'a@test.local');
    expect(p.name, 'Aziza');
    expect(p.preferredStyles, {StyleOption.values.firstWhere((o) => o.wire == 'casual')});
    expect(p.favoriteColors, {ColorOption.values.firstWhere((o) => o.wire == 'navy')});
  });

  test('hasStylePreferences counts values the app does not know yet', () async {
    final h = Harness([
      JsonReply(200, profileJson(preferredStyles: ['future-style'], favoriteColors: [], dislikedColors: [])),
    ], token: 't');
    expect(await ProfileRepository(h.client).hasStylePreferences(), isTrue);
  });

  test('hasStylePreferences is false without preferences', () async {
    final h = Harness([JsonReply(200, profileJson(noPreferences: true))], token: 't');
    expect(await ProfileRepository(h.client).hasStylePreferences(), isFalse);
  });

  test('update sends one PATCH with exactly the patch', () async {
    final h = Harness([JsonReply(200, patchResponseJson())], token: 't');
    await ProfileRepository(h.client).update({'name': 'Yangi'});
    expect(h.adapter.sent, hasLength(1));
    expect(h.adapter.sent.single.options.method, 'PATCH');
    expect(h.adapter.sent.single.bodyText, '{"name":"Yangi"}');
  });

  test('update refuses a value outside the contract before sending anything', () async {
    final h = Harness([JsonReply(200, patchResponseJson())], token: 't');
    await expectLater(ProfileRepository(h.client).update({'name': 42}), throwsA(isA<ArgumentError>()));
    expect(h.adapter.sent, isEmpty);
  });
}
