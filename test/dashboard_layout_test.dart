import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/storage/storage_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/provider/graphProvider.dart';
import 'package:media_house/app/provider/mediaHouseProvider.dart';
import 'package:media_house/app/provider/settelementProvider.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/provider/user_provider.dart';
import 'package:media_house/app/ui/pages/dashboard_page/dashboardpage.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Settlements need the native storage layer; not under test here.
class _NoNetworkSettlements extends SettelementProvider {
  @override
  Future<void> fetchForCurrentMediaHouse({int? page, int? size}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The app initialises storage in main(); the dashboard reads its cache.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await StorageService.initialize();
  });

  for (final dark in [false, true]) {
    for (final size in const [
      Size(1440, 1000),
      Size(900, 1100),
      Size(400, 900)
    ]) {
      testWidgets(
          '${dark ? 'dark' : 'light'} ${size.width.toInt()}px: Purchase '
          'Transactions sits below Performance; no overflow', (tester) async {
        SharedPreferences.setMockInitialValues({
          'loggedUser': jsonEncode({'id': 7, 'firstName': 'Demo'}),
          'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo House'}),
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final client = MockClient((r) async {
          if (r.url.path.contains('/user/getUser/')) {
            return http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'user': {'id': 7, 'firstName': 'Demo'}
                  }
                }),
                200,
                headers: {'content-type': 'application/json'});
          }
          // The production house and its dashboard figures, so the
          // figures render (missing ones would show the error card).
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
          if (r.url.path.contains('getMediaHouseDashboardCountForAdmin')) {
            return http.Response(
                jsonEncode({'isSuccess': true, 'data': {'totalViews': 12}}),
                200,
                headers: {'content-type': 'application/json'});
          }
          // Other dashboard data: empty but valid.
          return http.Response(jsonEncode({'success': true, 'data': {}}), 200,
              headers: {'content-type': 'application/json'});
        });
        await http.runWithClient(() async {
          await tester.pumpWidget(MultiProvider(
            providers: [
              ChangeNotifierProvider(
                  create: (_) => ThemeProvider(isDark: dark)),
              ChangeNotifierProvider(create: (_) => MediaHouseProvider()),
              ChangeNotifierProvider(create: (_) => UserProvider()),
              ChangeNotifierProvider(create: (_) => GraphProvider()),
              ChangeNotifierProvider<SettelementProvider>(
                  create: (_) => _NoNetworkSettlements()),
            ],
            child: MaterialApp(home: DashboardPage()),
          ));
          await tester.pump(const Duration(seconds: 2));
        }, () => client);

        double top(String text) => tester.getTopLeft(find.text(text).first).dy;
        for (final heading in const [
          'Overview',
          'Financial Breakdown',
          'Performance',
          'Purchase Transactions',
          'Weekly settlements',
        ]) {
          expect(find.text(heading), findsWidgets, reason: heading);
        }
        expect(top('Overview') < top('Financial Breakdown'), isTrue);
        expect(top('Financial Breakdown') < top('Performance'), isTrue);
        expect(top('Performance') < top('Purchase Transactions'), isTrue);
        expect(
            top('Purchase Transactions') < top('Weekly settlements'), isTrue);
        // Summary cards still all present.
        for (final card in const [
          'Final Net Share',
          'Customer Payment',
          'Total Views',
          'Live Content',
          'Pending Content',
          'Upcoming Content',
        ]) {
          expect(find.text(card), findsWidgets, reason: card);
        }
        final overflow = tester.takeException();
        expect(overflow, isNull);
        await _unmountChart(tester);
      });
    }
  }
}

/// syncfusion_flutter_charts asserts "A disposed RenderObject was mutated"
/// (RenderChartFadeTransition) while its element unmounts in test mode — a
/// library teardown quirk (see test/analytics_theme_test.dart). Unmount the
/// page explicitly and ignore only that specific error.
Future<void> _unmountChart(WidgetTester tester) async {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.toString();
    if (text.contains('A disposed RenderObject was mutated') &&
        text.contains('RenderChartFadeTransition')) {
      return;
    }
    original?.call(details);
  };
  try {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  } finally {
    FlutterError.onError = original;
  }
}
