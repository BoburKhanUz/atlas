import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'app_harness.dart';

/// The delete on the item page, as the user sees it (the notifier's rules
/// are in item_delete_test.dart).
void main() {
  Future<App> openItem(WidgetTester tester, FakeReply deleteReply) async {
    final app = App(tester)..item = (id, r) => r.method == 'DELETE' ? deleteReply : null;
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    await app.tap(find.byKey(const Key('item.delete')));
    await app.tap(find.byKey(const Key('item.confirmDelete')));
    return app;
  }

  RoundIconButton button(WidgetTester tester, String key) => tester.widget<RoundIconButton>(find.byKey(Key(key)));

  testWidgets('refused: the reason in a snack bar; the page stays, edit and delete work again', (tester) async {
    await openItem(tester, JsonReply(500, errorBody('INTERNAL')));
    expect(find.text('Serverda xatolik yuz berdi. Birozdan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
    expect(find.text('Kiyim o‘chirildi'), findsNothing);
    expect(find.byType(ItemDetailScreen), findsOneWidget);
    expect(button(tester, 'item.delete').loading, isFalse);
    expect(button(tester, 'item.delete').onPressed, isNotNull);
    expect(button(tester, 'item.edit').onPressed, isNotNull);
  });

  testWidgets('already gone on the server (404): the page closes with "Kiyim o‘chirildi"', (tester) async {
    await openItem(tester, JsonReply(404, errorBody('NOT_FOUND')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    expect(find.byType(ItemDetailScreen), findsNothing);
    expect(find.text('Kiyim o‘chirildi'), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.item.a')), findsNothing);
    expect(find.byKey(const Key('wardrobe.item.b')), findsOneWidget);
  });

  testWidgets('while the delete runs: edit and delete are off, the delete shows it is busy', (tester) async {
    final app = App(tester);
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.pump(const Duration(seconds: 1));
    final gate = app.h.backend.gates['${P.wardrobe}/a'] = Gate();
    await app.tap(find.byKey(const Key('item.delete')));
    await app.tap(find.byKey(const Key('item.confirmDelete')));
    expect(button(tester, 'item.delete').loading, isTrue);
    expect(button(tester, 'item.delete').onPressed, isNull);
    expect(button(tester, 'item.edit').onPressed, isNull);
    gate.open();
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ItemDetailScreen), findsNothing);
    expect(find.text('Kiyim o‘chirildi'), findsOneWidget);
  });
}
