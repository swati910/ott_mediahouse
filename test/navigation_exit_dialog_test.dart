import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/ui/NavigationPage.dart';

import 'support/portal_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PortalHarness.install();

  testWidgets(
      'Back while the exit dialog is open closes it (no second dialog is '
      'stacked); the next Back opens exactly one again', (tester) async {
    await PortalHarness.run(tester, () async {
      await tester.pumpWidget(PortalHarness.app(const NavigationPage()));
      await PortalHarness.settle(tester);
      await PortalHarness.systemBack(tester);
      expect(find.text('Exit Application'), findsOneWidget);
      await PortalHarness.systemBack(tester);
      expect(find.text('Exit Application'), findsNothing);
      expect(find.byType(NavigationPage), findsOneWidget);
      await PortalHarness.systemBack(tester);
      expect(find.text('Exit Application'), findsOneWidget);
      expect(platformCalls, isNot(contains('SystemNavigator.pop')));
      await PortalHarness.finish(tester);
    });
  });
}
