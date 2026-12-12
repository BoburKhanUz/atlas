import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'journeys/auth.dart' as auth;
import 'journeys/delete_account.dart' as delete_account;
import 'journeys/outfit.dart' as outfit;
import 'journeys/stylist.dart' as stylist;
import 'journeys/wardrobe.dart' as wardrobe;
import 'support/journey.dart';

/// The device journeys of docs/plan/M6.md, in one app build: each starts the
/// app as after a fresh install and registers its own account, so they do
/// not depend on each other or on their order.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // A tap or a drag (scrolling a list) that would land on another widget
  // fails where it happens, not as a later "not shown".
  WidgetController.hitTestWarningShouldBeFatal = true;
  setUpAll(waitForResponsiveServer);

  group('1 sign up and sign in', auth.main);
  group('2 add an item', wardrobe.main);
  group('3 outfits', outfit.main);
  group('4 stylist', stylist.main);
  group('5 delete the account', delete_account.main);
}
