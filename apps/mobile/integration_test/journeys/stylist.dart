import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/garments.dart';
import '../support/journey.dart';

/// Journey 4 (docs/plan/M6.md): a question to the stylist gets an answer
/// (the server's demo stylist: no paid AI), and the conversation is kept.
void main() {
  testWidgets('the stylist answers a question and the conversation is kept', (tester) async {
    final app = JourneyApp(tester);
    await app.start();
    await app.registerNewUser();
    await app.tab('Garderob');
    await app.waitFor(find.byKey(const Key('wardrobe.empty')));
    await app.addGarment(Garment.jeans);

    await app.tab('Stilist');
    await app.tapKey('stylist.start');
    const question = 'Jinsi bilan nima kiysam bo‘ladi?';
    await app.type('chat.input', question);
    await app.tapKey('chat.send');

    // Both messages in the conversation itself (the question is also in the
    // input field until it is sent). The question shows at once; the
    // server's worker prepares the answer and the chat reads it.
    final messages = find.byKey(const Key('chat.messages'));
    await app.waitFor(find.descendant(of: messages, matching: find.text(question)));
    await app.waitFor(find.descendant(of: messages, matching: find.textContaining('Demo rejim')));

    await app.tapKey('chat.back');
    await app.waitFor(keyed(RegExp(r'^stylist\.conversation\.[^.]+$')));
  });
}
