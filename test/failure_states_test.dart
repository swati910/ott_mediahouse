import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/ui/pages/dashboard_page/dashboardpage.dart';
import 'package:media_house/app/ui/pages/help%20support%20page/helpDesk.dart';
import 'package:media_house/app/ui/pages/profile%20page/component/EditProfilePage.dart';
import 'package:media_house/app/ui/pages/released_content_page/released_content.dart';

import 'support/portal_harness.dart';

/// When a screen's request fails, it must say so (with Retry where the
/// screen has it) instead of showing ₹0 figures or "nothing found".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PortalHarness.install();

  http.Response respond(http.Request r) {
    // The production house loads (so the dashboard request is made); every
    // data request fails with HTTP 500.
    if (r.url.path.contains('/MediaHouse/getByUserId')) {
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'MediaHouse': {'id': 3, 'mediaHouseName': 'Demo House'}
            }
          }),
          200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response(jsonEncode({'message': 'Internal error'}), 500,
        headers: {'content-type': 'application/json'});
  }

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      final t = d.toString();
      if (d.library == 'image resource service') return;
      if (t.contains('RenderChartFadeTransition')) return;
      previous?.call(d);
    };
    addTearDown(() => FlutterError.onError = previous);
    final done = Completer<void>();
    runZonedGuarded(() async {
      await http.runWithClient(() async {
        await tester.pumpWidget(PortalHarness.app(Scaffold(body: page)));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }, () => MockClient((r) async => respond(r)));
      done.complete();
    }, (e, st) {
      if ('$st'.contains('universal_html')) return;
      if (!done.isCompleted) done.completeError(e, st);
    });
    await done.future;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('Dashboard: failed figures show an error, not ₹0 cards',
      (tester) async {
    await pumpPage(tester, DashboardPage());
    expect(find.byKey(const Key('dashboardOverviewError')), findsOneWidget);
    expect(find.byKey(const Key('dashboardFinancialError')), findsOneWidget);
    expect(find.text('Final Net Share'), findsNothing);
    expect(find.text('Retry'), findsWidgets);
    expect(find.byKey(const Key('transactionsError')), findsOneWidget);
    expect(find.text('No purchase transactions found yet.'), findsNothing);
    await unmount(tester);
  });

  testWidgets('Released Content: failure shows error + Retry',
      (tester) async {
    await pumpPage(tester, ReleasedContentPage());
    // Either the page's own error or the provider error must be visible,
    // never "No released content found".
    expect(find.text('No released content found'), findsNothing);
    expect(find.byKey(const Key('releasedContentError')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Help Desk: failure shows error + Retry, not "no tickets"',
      (tester) async {
    await pumpPage(tester, HelpDeskPage());
    expect(find.byKey(const Key('helpDeskLoadError')), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Edit Profile: failure shows error + Retry, not a spinner',
      (tester) async {
    await pumpPage(tester, EditProfilePage());
    // The production house loads here, so the form renders; with no
    // production house it shows the error instead (covered by the smoke
    // test). No endless spinner either way.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await unmount(tester);
  });
}
