import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/config/routes/app_routes.dart';
import 'package:media_house/app/config/routes/routes.dart';
import 'package:media_house/app/ui/NavigationPage.dart';
import 'package:media_house/app/ui/pages/sign%20in%20page/SignInPage.dart';
import 'package:media_house/app/ui/pages/sign%20in%20page/otp_screen.dart';

import 'support/portal_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PortalHarness.install();

  testWidgets('/splash without arguments does not crash', (tester) async {
    expect(
        () => RouteGenerator.generateRoute(
            const RouteSettings(name: AppRoutes.entry)),
        returnsNormally);
  });

  testWidgets(
      'successful OTP login leaves only the dashboard: Back shows the exit '
      'dialog instead of returning to login', (tester) async {
    await PortalHarness.run(tester, () async {
      await tester.pumpWidget(
          PortalHarness.app(const SignInPage(), user: OkUserProvider()));
      await PortalHarness.settle(tester);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      unawaited(nav.push(MaterialPageRoute(
          builder: (_) => const OtpVerificationPage(
              mobileNumber: '9999999999', password: 'x'))));
      await PortalHarness.settle(tester);
      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.tap(find.text('Verify'));
      await PortalHarness.settle(tester);

      expect(find.byType(NavigationPage), findsOneWidget);
      expect(find.byType(SignInPage, skipOffstage: false), findsNothing);
      expect(
          find.byType(OtpVerificationPage, skipOffstage: false), findsNothing);

      await PortalHarness.systemBack(tester);
      expect(find.text('Exit Application'), findsOneWidget);
      await tester.tap(find.byKey(const Key('exitCancel')));
      await PortalHarness.settle(tester);
      expect(find.text('Exit Application'), findsNothing);
      expect(find.byType(NavigationPage), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
      await PortalHarness.finish(tester);
    });
  });
}
