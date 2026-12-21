import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/ui/NavigationPage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/portal_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PortalHarness.install();

  testWidgets(
      'Back on another section returns to Dashboard first; on Dashboard it '
      'asks to exit, and Exit leaves without logging out', (tester) async {
    await PortalHarness.run(tester, () async {
      await tester.pumpWidget(PortalHarness.app(const NavigationPage()));
      await PortalHarness.settle(tester);
      await tester.tap(find.text('Settlement'));
      await PortalHarness.settle(tester);

      await PortalHarness.systemBack(tester);
      expect(find.text('Exit Application'), findsNothing);

      await PortalHarness.systemBack(tester);
      expect(find.text('Exit Application'), findsOneWidget);
      expect(find.text('Are you sure you want to exit the application?'),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('exitConfirm')));
      await PortalHarness.settle(tester);
      expect(platformCalls, contains('SystemNavigator.pop'));
      // Session kept: the stored user is still there.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('loggedUser'), isNotNull);
      await PortalHarness.finish(tester);
    });
  });
}
