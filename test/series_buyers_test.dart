import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:media_house/app/core/analytics/series_buyers_service.dart';
import 'package:media_house/app/ui/pages/sereis/components/series_buyers_section.dart';
import 'package:media_house/data/models/response/series_buyers_models.dart';
import 'package:media_house/data/models/response/series_detail_response.dart';
import 'package:media_house/data/themes/custom_theme.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

List<SeasonBundle> _sampleSeasons() => [
      SeasonBundle(
        season: Season(id: 101, seasonNumber: 1, title: 'Origins'),
        episodes: [
          Episode(id: 1001, episodeNumber: 1, title: 'Pilot', seasonId: 101),
          Episode(id: 1002, episodeNumber: 2, title: 'Spark', seasonId: 101),
        ],
      ),
      SeasonBundle(
        season: Season(id: 202, seasonNumber: 2, title: 'Storm'),
        episodes: [
          Episode(id: 2001, episodeNumber: 1, title: 'Rising', seasonId: 202),
        ],
      ),
    ];

Future<List<String>> _pumpSection(
  WidgetTester tester, {
  bool dark = false,
  Size size = const Size(1280, 900),
  SeriesBuyersController? controller,
  bool failBuyers = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final urls = <String>[];
  final service = SeriesBuyersService(
    get: (url) async {
      urls.add(url);
      if (url.contains('api/contentList/getUsersByContentId')) {
        if (failBuyers) return _json({'message': 'server error'}, 500);
        return _json({
          'success': true,
          'data': {
            'content': [
              {
                'id': 1,
                'userId': 501,
                'userName': 'Kavya Mehta',
                'amountPaid': 99.5,
                'purchaseDate': '2026-12-10T10:30:00',
                'paymentStatus': 'SUCCESS',
                'city': 'Pune',
                'state': 'Maharashtra',
                'country': 'India',
                'transactionId': 'TXN-SER-01',
              },
            ],
            'number': 0,
            'size': 10,
            'totalElements': 1,
            'totalPages': 1,
          },
        });
      }
      if (url.contains('/analytics/summary')) {
        return _json({
          'data': {
            'totalUniqueBuyers': 1,
            'fullSeriesPurchases': 1,
            'seasonPurchases': 0,
            'episodePurchases': 0,
            'totalTransactions': 1,
            'totalPurchaseAmount': 99.5,
          },
        });
      }
      if (url.contains('/season/101/analytics')) {
        return _json({
          'data': {
            'uniqueBuyers': 3,
            'seasonPurchases': 3,
            'totalRevenue': 150.0,
            'productionHouseRevenue': 67.5,
          },
        });
      }
      if (url.contains('/episode/1002/analytics')) {
        return _json({
          'data': {
            'uniqueBuyers': 2,
            'episodePurchases': 2,
            'totalRevenue': 20.0,
            'productionHouseRevenue': 9.0,
          },
        });
      }
      return _json({'message': 'not found'}, 404);
    },
  );

  await tester.pumpWidget(MaterialApp(
    theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
    home: Scaffold(
      body: SingleChildScrollView(
        child: SeriesBuyersSection(
          seriesId: 55,
          contentId: 999,
          seasons: _sampleSeasons(),
          controller: controller,
          service: service,
        ),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  return urls;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SeriesBuyersFilter', () {
    test('uses only ContentList query params and clears invalid episode on season change',
        () {
      const f = SeriesBuyersFilter(
        keyword: 'kavya',
        startDate: '2026-12-01',
        endDate: '2026-12-21',
        country: 'India',
        state: 'Maharashtra',
        district: 'Pune',
        taluka: 'Haveli',
        city: 'Pune',
        pincode: '411001',
        gender: 'FEMALE',
        seasonId: 101,
        episodeId: 1002,
        purchaseType: 'FULL_SERIES',
        paymentStatus: 'SUCCESS',
      );
      final query = f.toContentBuyersQuery(999);
      expect(query['contentId'], '999');
      expect(query['keyword'], 'kavya');
      expect(query['country'], 'India');
      expect(query['district'], 'Pune');
      expect(query['taluka'], 'Haveli');
      expect(query['pincode'], '411001');
      expect(query['gender'], 'FEMALE');
      expect(query.containsKey('seasonId'), isFalse);
      expect(query.containsKey('episodeId'), isFalse);

      // Switching season clears episode 1002 because it is not in season 202.
      final updated = f.withSeason(202, validEpisodeIdsForSeason: {2001});
      expect(updated.seasonId, 202);
      expect(updated.episodeId, isNull);
      expect(updated.page, 0);
    });
  });

  group('SeriesBuyersSection widget behavior', () {
    testWidgets(
        'passes ContentList contentId (NOT seriesId) to getUsersByContentId',
        (tester) async {
      final urls = await _pumpSection(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Kavya Mehta'), findsOneWidget);
      expect(find.text('₹99.5000'), findsWidgets);

      final buyersUrl = urls.firstWhere(
        (u) => u.contains('api/contentList/getUsersByContentId'),
      );
      expect(buyersUrl, contains('contentId=999'));
      expect(buyersUrl, isNot(contains('contentId=55')));
      expect(
        urls.any((u) => u.contains('/ott/ott/series/55/analytics/summary')),
        isTrue,
      );
    });

    testWidgets(
        'controller navigates to Season and Episode tabs with DB IDs preselected',
        (tester) async {
      final ctrl = SeriesBuyersController();
      final urls = await _pumpSection(tester, controller: ctrl);
      expect(tester.takeException(), isNull);

      ctrl.openSeasonBuyers(101);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(
        urls.any((u) => u.contains('/ott/ott/series/55/season/101/analytics')),
        isTrue,
      );
      expect(find.text('₹67.5000'), findsOneWidget);
      expect(find.text('Buyer details are currently unavailable.'), findsOneWidget);

      ctrl.openEpisodeBuyers(seasonId: 101, episodeId: 1002);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(
        urls.any((u) => u.contains('/ott/ott/series/55/episode/1002/analytics')),
        isTrue,
      );
      expect(find.text('₹9.0000'), findsOneWidget);
      expect(find.text('Buyer details are currently unavailable.'), findsOneWidget);
      expect(find.textContaining('Swagger'), findsNothing);
      expect(find.textContaining('Backend API pending'), findsNothing);

      // Never passes seasonId or episodeId to ContentList buyers API.
      final contentBuyersCalls = urls
          .where((u) => u.contains('api/contentList/getUsersByContentId'))
          .toList();
      expect(contentBuyersCalls.length, 1);
      ctrl.dispose();
    });

    testWidgets('shows Buyer Details dialog with Customer, Summary, History',
        (tester) async {
      await _pumpSection(tester);
      await tester.tap(find.text('View Details'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('CUSTOMER DETAILS'), findsOneWidget);
      expect(find.text('PURCHASE SUMMARY'), findsOneWidget);
      expect(find.text('PURCHASE HISTORY'), findsOneWidget);
      expect(find.text('Pune, Maharashtra, India'), findsWidgets);
    });

    testWidgets('error state renders Retry without faking zero buyers',
        (tester) async {
      await _pumpSection(tester, failBuyers: true);
      expect(tester.takeException(), isNull);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Kavya Mehta'), findsNothing);
    });

    for (final dark in [false, true]) {
      for (final width in [1440.0, 768.0, 390.0, 360.0]) {
        testWidgets(
            'renders cleanly at ${width.toInt()}px (${dark ? 'dark' : 'light'})',
            (tester) async {
          await _pumpSection(tester, dark: dark, size: Size(width, 900));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
