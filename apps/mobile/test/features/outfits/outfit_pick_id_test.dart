import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';
import 'outfit_pick_test.dart' show Picks;

/// An outfit stored from a generation names its stylist's choice (`pickId`):
/// the server checks the text against it, and the outfit's page can then
/// offer "Shikoyat qilish" on that text (docs/plan/R4.md).
void main() {
  Map<String, Object?> body(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;

  testWidgets('a saved outfit and one stored for its page both send pickId', (tester) async {
    final p = Picks(tester);
    await p.start();
    await p.run(p.ctl.save('t1'));
    await p.run(p.ctl.stored('t2'));
    final posts = p.h.backend.to(P.outfits).where((r) => r.method == 'POST').toList();
    expect([for (final r in posts) body(r)['pickId']], ['p1', 'p1']);
    expect([for (final r in posts) body(r)['isSaved']], [true, false]);
    p.end();
  });

  testWidgets('a generation without a choice sends no pickId', (tester) async {
    final p = Picks(tester);
    p.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson()))]);
    await p.start();
    await p.run(p.ctl.save('t1'));
    final post = p.h.backend.to(P.outfits).where((r) => r.method == 'POST').single;
    expect(body(post).containsKey('pickId'), isFalse);
    p.end();
  });
}
