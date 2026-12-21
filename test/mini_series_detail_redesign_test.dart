import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/analytics/mini_series_detail_analytics_service.dart';
import 'package:media_house/app/core/constant/prefrense_constant.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/mini_series_analytics_widgets.dart';
import 'package:media_house/app/ui/pages/shorts/components/short_master_page.dart';
import 'package:media_house/data/models/response/mini_series_analytics_models.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

Map<String, dynamic> _detail() => {
      'id': 1,
      'title': 'Yeshu - A Divine Tale',
      'description': 'A divine journey of faith and hope.',
      'poster': 'https://cdn/poster.jpeg',
      'totalParts': 5,
      'coinsPerPart': 1.5,
      'creatorName': 'Nitin Sir',
      'viewCount': 1234,
      'likeCount': 56,
      'trending': true,
      'category': 'Inspirational',
      'rentlDuration': 'Seven Days',
      'languageList': [
        {'language': 'English'},
        {'language': 'Hindi'},
      ],
      'parts': [
        {
          'partId': '11',
          'partNumber': 1,
          'title': 'The Beginning',
          'coins': 0,
          'videoUrl': 'https://cdn/v1.m3u8',
          'thumbnail': '',
          'durationSec': 95,
          'views': 410,
          'likes': 19,
          'isFreePreview': true,
        },
        {
          'partId': '12',
          'partNumber': 2,
          'title': 'The Calling',
          'coins': 5,
          'videoUrl': 'https://cdn/v2.m3u8',
          'thumbnail': 'https://cdn/t2.jpg',
          'durationSec': 185,
          'views': 824,
          'likes': 37,
          'isFreePreview': false,
        },
      ],
      'crewList': ['Meena'],
      'approvalStatus': 'APPROVED',
      'uploadDateTime': '2026-11-01T10:00:00',
    };

Map<String, dynamic> _summaryJson() => {
      'success': true,
      'data': {
        'miniSeriesId': 1,
        'title': 'Yeshu - A Divine Tale',
        'fullSeriesPrice': 25.0,
        'productionHouseNet': 12.7,
        'totalCustomerPayment': 100.0,
        'totalTransactions': 28,
        'uniqueBuyers': 17,
        'fullSeriesPurchasesCount': 8,
        'directPurchasesCount': 15,
        'giftOrdersCount': 5,
      },
    };

Map<String, dynamic> _chartJson() => {
      'success': true,
      'data': [
        {'label': 'Dec 15', 'productionHouseRevenue': 2.125},
        {'label': 'Dec 16', 'productionHouseRevenue': 5.4958},
        {'label': 'Dec 17', 'productionHouseRevenue': 3.8},
      ],
    };

Map<String, dynamic> _episodeAnalyticsJson() => {
      'success': true,
      'data': {
        'content': [
          {
            'episodeId': 11,
            'partNumber': 1,
            'title': 'The Beginning',
            'views': 410,
            'likes': 19,
            'directPurchasesCount': 0,
            'uniqueBuyers': 0,
            'productionHouseRevenue': 0.0,
          },
          {
            'episodeId': 12,
            'partNumber': 2,
            'title': 'The Calling',
            'views': 824,
            'likes': 37,
            'directPurchasesCount': 15,
            'uniqueBuyers': 11,
            'productionHouseRevenue': 5.4958,
            'fullSeriesAccessGrants': 8,
          },
        ],
        'page': 0,
        'size': 100,
        'totalElements': 2,
        'totalPages': 1,
      },
    };

Map<String, dynamic> _buyersJson() => {
      'success': true,
      'data': {
        'content': [
          {
            'customerId': 501,
            'buyerDisplayName': 'Aarav Patel',
            'buyerRef': 'USR-501',
            'fullSeriesPurchased': true,
            'purchasedEpisodeCount': 5,
            'purchasedEpisodeNumbers': [1, 2, 3, 4, 5],
            'totalAmountPaid': 25.0,
            'latestPurchaseAt': '2026-12-17T11:30:00',
          },
        ],
        'page': 0,
        'size': 20,
        'totalElements': 1,
        'totalPages': 1,
      },
    };

Map<String, dynamic> _giftsJson() => {
      'success': true,
      'data': {
        'summary': {
          'totalGiftOrders': 5,
          'totalGiftUnits': 12,
          'redeemedGifts': 7,
          'unredeemedGifts': 5,
          'giftRevenue': 60.0,
        },
        'content': [
          {
            'orderReference': 'GFT-9001',
            'purchaserDisplayName': 'Priya Nair',
            'giftType': 'Full Series Gift',
            'quantity': 3,
            'amount': 30.0,
            'productionHouseRevenue': 12.7,
            'status': 'PARTIALLY_CLAIMED',
            'giftCode': 'SECRETABCDEF9876',
            'purchaseDateTime': '2026-12-16T09:00:00',
          },
        ],
        'page': 0,
        'size': 20,
        'totalElements': 1,
        'totalPages': 1,
      },
    };

Map<String, dynamic> _likesJson() => {
      'success': true,
      'data': {
        'content': [
          {
            'userId': 901,
            'displayName': 'Meera Joshi',
            'episodeNumber': 2,
            'likedAt': '2026-12-17T14:20:00',
          },
        ],
        'page': 0,
        'size': 20,
        'totalElements': 1,
        'totalPages': 1,
      },
    };

Map<String, dynamic> _settlementsJson() => {
      'success': true,
      'data': {
        'totalEarnings': 12.7,
        'settledAmount': null,
        'pendingAmount': null,
        'totalDeductions': 1.27,
        'netPayableAmount': 11.43,
        'attributionGapNote':
            'Legacy settlement rows are not content-tagged; settled and pending amounts are not invented.',
        'settlements': [],
      },
    };

Future<List<String>> _pumpRedesign(
  WidgetTester tester, {
  bool dark = false,
  Size size = const Size(1440, 900),
  bool failSummary = false,
  bool omitBreakdown = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    SharedPreferencesConstant.currentUser: jsonEncode({'id': 77}),
  });

  final analyticsUrls = <String>[];
  final analyticsService = MiniSeriesDetailAnalyticsService(
    get: (url) async {
      analyticsUrls.add(url);
      if (url.contains('/revenue-summary')) {
        if (failSummary) return _json({'message': 'boom'}, 500);
        if (omitBreakdown) {
          return _json({
            'success': true,
            'data': {
              'productionHouseNet': 5.4958,
              'totalCustomerPayment': 10.0,
            },
          });
        }
        return _json(_summaryJson());
      }
      if (url.contains('/revenue-chart')) return _json(_chartJson());
      if (url.contains('/episodes/analytics')) {
        return _json(_episodeAnalyticsJson());
      }
      if (url.contains('/buyers/') && url.contains('/purchase-history')) {
        return _json({
          'success': true,
          'data': {
            'content': [
              {
                'transactionId': 'TXN-100',
                'purchaseType': 'GIFT_REDEMPTION',
                'finalAmount': 0,
                'paymentStatus': 'CLAIMED',
              },
            ],
            'page': 0,
            'size': 20,
            'totalElements': 1,
            'totalPages': 1,
          },
        });
      }
      if (url.contains('/buyers')) return _json(_buyersJson());
      if (url.contains('/episodes/') && url.contains('/purchases')) {
        return _json({
          'success': true,
          'data': {
            'content': [
              {
                'transactionId': 'TXN-EP-12',
                'buyerDisplayName': 'Rohan Shah',
                'purchaseType': 'EPISODE',
                'episodeNumber': 2,
                'purchaseAmount': 5.0,
                'discountAmount': 0.0,
                'finalAmount': 5.0,
                'productionHouseEarnings': 2.1,
                'paymentStatus': 'SUCCESS',
                'purchaseDateTime': '2026-12-17T10:00:00',
              },
            ],
            'page': 0,
            'size': 20,
            'totalElements': 1,
            'totalPages': 1,
          },
        });
      }
      if (url.contains('/gift-purchases')) return _json(_giftsJson());
      if (url.contains('/liked-users')) return _json(_likesJson());
      if (url.contains('/settlement-details')) {
        return _json(_settlementsJson());
      }
      return _json({'message': 'not found'}, 404);
    },
  );

  final client = MockClient((r) async {
    if (r.url.path.endsWith('/api/shortsMaster/1')) {
      return _json({'success': true, 'data': _detail()});
    }
    if (r.url.path.endsWith('/api/Cast/getByShortId')) {
      return _json({'success': true, 'data': []});
    }
    return _json({'message': 'not found'}, 404);
  });

  await http.runWithClient(() async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => ShortProvider(),
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: ShortMasterPage(
          shortId: 1,
          analyticsService: analyticsService,
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 400));
  }, () => client);

  return analyticsUrls;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Formatting & security helpers', () {
    test('formats currency with 4 decimal places and preserves null as dash',
        () {
      expect(formatMiniSeriesInr(5.4958), '₹5.4958');
      expect(formatMiniSeriesInr(12.7), '₹12.7000');
      expect(formatMiniSeriesInr(100), '₹100.0000');
      expect(formatMiniSeriesInr(null), '—');
    });

    test('masks gift redemption codes so full code is never exposed', () {
      expect(maskGiftCode('SECRETABCDEF9876'), '••••••••••••9876');
      expect(maskGiftCode('1234'), '••••');
      expect(maskGiftCode(null), isNull);
    });

    test('chart groupBy only offers API-supported DAY, MONTH, YEAR', () {
      expect(
        MiniSeriesChartGroupBy.values.map((e) => e.apiValue).toList(),
        ['DAY', 'MONTH', 'YEAR'],
      );
    });

    test('date presets calculate exact inclusive ranges', () {
      final now = DateTime(2026, 12, 21);
      final today = MiniSeriesDateFilter.fromPreset(
        MiniSeriesDatePreset.today,
        now: now,
      );
      expect(today.startDateParam, '2026-12-21');
      expect(today.endDateParam, '2026-12-21');

      final last7 = MiniSeriesDateFilter.fromPreset(
        MiniSeriesDatePreset.last7Days,
        now: now,
      );
      expect(last7.startDateParam, '2026-12-15');
      expect(last7.endDateParam, '2026-12-21');

      final lastMonth = MiniSeriesDateFilter.fromPreset(
        MiniSeriesDatePreset.lastMonth,
        now: now,
      );
      expect(lastMonth.startDateParam, '2026-11-01');
      expect(lastMonth.endDateParam, '2026-11-30');
    });
  });

  group('Responsive layout without overflow (Light & Dark)', () {
    for (final dark in [false, true]) {
      for (final width in [1920.0, 1440.0, 1280.0, 1024.0, 768.0, 430.0, 390.0, 360.0]) {
        testWidgets(
            'Overview renders cleanly at ${width.toInt()}px (${dark ? 'dark' : 'light'})',
            (tester) async {
          final urls = await _pumpRedesign(
            tester,
            dark: dark,
            size: Size(width, 900),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Revenue Overview'), findsOneWidget);
          expect(find.text('₹12.7000'), findsOneWidget);
          expect(find.text('₹100.0000'), findsOneWidget);
          expect(find.text('28'), findsWidgets);
          expect(find.text('17'), findsOneWidget);
          expect(find.text('Earnings Trend'), findsOneWidget);
          expect(find.text('Purchase Breakdown'), findsOneWidget);
          expect(find.text('Episode Performance'), findsOneWidget);
          expect(find.text('Sample Data'), findsNothing);

          // Only Overview APIs loaded initially (no unnecessary tab calls).
          expect(urls.any((u) => u.contains('/revenue-summary')), isTrue);
          expect(urls.any((u) => u.contains('/revenue-chart')), isTrue);
          expect(urls.any((u) => u.contains('/episodes/analytics')), isTrue);
          expect(urls.any((u) => u.contains('/gift-purchases')), isFalse);
          expect(urls.any((u) => u.contains('/liked-users')), isFalse);
          expect(urls.any((u) => u.contains('/settlement-details')), isFalse);
        });
      }
    }
  });

  group('Tab navigation, lazy loading, error isolation & privacy', () {
    testWidgets('switching tabs loads each tab API once and masks gift codes',
        (tester) async {
      final urls = await _pumpRedesign(tester);
      expect(tester.takeException(), isNull);

      // View All Episodes navigates to Episodes tab.
      await tester.ensureVisible(find.byKey(const Key('viewAllEpisodesBtn')));
      await tester.tap(find.byKey(const Key('viewAllEpisodesBtn')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('View Analytics'), findsWidgets);

      // Buyers tab loads /buyers once.
      await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Buyers')));
      await tester.tap(find.byKey(const Key('miniSeriesTab-Buyers')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Aarav Patel'), findsOneWidget);
      expect(urls.where((u) => u.contains('/buyers')).length, 1);

      // Purchases tab loads episode purchases.
      await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Purchases')));
      await tester.tap(find.byKey(const Key('miniSeriesTab-Purchases')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('TXN-EP-12'), findsOneWidget);

      // Gifts tab masks secret gift code.
      await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Gifts')));
      await tester.tap(find.byKey(const Key('miniSeriesTab-Gifts')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Priya Nair'), findsOneWidget);
      expect(find.textContaining('SECRETABCDEF9876'), findsNothing);
      expect(find.textContaining('9876'), findsOneWidget);

      // Header Likes count navigates to Likes tab.
      await tester.ensureVisible(find.byKey(const Key('miniSeriesHeaderLikesLink')));
      await tester.tap(find.byKey(const Key('miniSeriesHeaderLikesLink')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Meera Joshi'), findsOneWidget);

      // Settlements tab shows attribution gap note and null-safe dashes.
      await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Settlements')));
      await tester.tap(find.byKey(const Key('miniSeriesTab-Settlements')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Legacy settlement rows'), findsWidgets);
      expect(find.text('₹11.4300'), findsOneWidget);

      // Switching back to Overview does not re-fetch summary.
      await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Overview')));
      await tester.tap(find.byKey(const Key('miniSeriesTab-Overview')));
      await tester.pump();
      expect(urls.where((u) => u.contains('/revenue-summary')).length, 1);
    });

    testWidgets('summary failure isolates error while chart & episodes render',
        (tester) async {
      await _pumpRedesign(tester, failSummary: true);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('miniSeriesSummaryError')), findsOneWidget);
      expect(find.byKey(const Key('kpiYourEarnings')), findsNothing);
      expect(find.text('Episode Performance'), findsOneWidget);
      expect(find.text('Earnings Trend'), findsOneWidget);
    });

    testWidgets('missing breakdown counts show unavailable state honestly',
        (tester) async {
      await _pumpRedesign(tester, omitBreakdown: true);
      expect(tester.takeException(), isNull);
      expect(find.text('Breakdown unavailable'), findsOneWidget);
      expect(find.text('₹5.4958'), findsWidgets);
    });
  });
}
