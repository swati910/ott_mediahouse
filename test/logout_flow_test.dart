import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/ui/NavigationPage.dart';
import 'package:media_house/app/ui/pages/profile%20page/ProfilePage.dart';
import 'package:media_house/app/ui/pages/sign%20in%20page/SignInPage.dart';

import 'support/portal_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PortalHarness.install();

  testWidgets(
      'Logout asks first (Cancel keeps the session); Logout leaves only '
      'the login screen', (tester) async {
    await PortalHarness.run(tester, () async {
      await tester.pumpWidget(PortalHarness.app(const NavigationPage()));
      await PortalHarness.settle(tester);
      await tester.tap(find.text('Profile').last);
      await PortalHarness.settle(tester);
      expect(find.byType(ProfilePage), findsOneWidget);

      await tester.ensureVisible(find.text('Logout'));
      await tester.tap(find.text('Logout'));
      await PortalHarness.settle(tester);
      expect(find.text('Are you sure you want to log out of your account?'),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('logoutCancel')));
      await PortalHarness.settle(tester);
      expect(find.byType(ProfilePage), findsOneWidget);

      await tester.tap(find.text('Logout'));
      await PortalHarness.settle(tester);
      await tester.tap(find.byKey(const Key('logoutConfirm')));
      await PortalHarness.settle(tester);
      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.byType(NavigationPage, skipOffstage: false), findsNothing);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      expect(nav.canPop(), isFalse);
      await PortalHarness.finish(tester);
    });
  });
}
