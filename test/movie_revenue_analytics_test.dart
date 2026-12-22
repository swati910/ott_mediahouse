import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/analytics/movie_revenue_analytics_service.dart';
import 'package:media_house/app/ui/pages/analytics_page/movie_revenue_analytics_section.dart';

String _contentPage(List<Map<String, dynamic>> items, {int totalPages = 1}) =>
    jsonEncode({
      'success': true,
      'data': {'contentList': items, 'totalPages': totalPages, 'currentPage': 0},
    });

String _revenue(Map<String, dynamic> data) =>
    jsonEncode({'success': true, 'statusCode': 200, 'data': data});

void main() {
  group('MovieRevenueAnalyticsService', () {
    test('revenue request is scoped to the session production house and the '
        'selected movie, with the documented date filters', () async {
      final urls = <String>[];
      final service = MovieRevenueAnalyticsService(get: (url) async {
        urls.add(url);
        return AnalyticsHttpResult(200,
            _revenue({'customerPayment': 100, 'grossRevenue': 70, 'netRevenue': 63}));
      });

      final result = await service.fetchRevenue(
        productionHouseId: 21,
        contentId: 501,
        fromDate: '2026-11-01',
        toDate: '2026-11-04',
      );

      final uri = Uri.parse(urls.single);
      expect(uri.path,
          endsWith('/api/v1/analytics/production-house/21/content-revenue'));
      expect(uri.queryParameters['contentId'], '501');
      expect(uri.queryParameters['fromDate'], '2026-11-01');
      expect(uri.queryParameters['toDate'], '2026-11-04');
      expect(result.summary!.customerPayment, 100);
      expect(result.summary!.grossRevenue, 70);
      expect(result.summary!.netRevenue, 63);
    });

    test('no dates = all-time request (no date parameters)', () async {
      final urls = <String>[];
      final service = MovieRevenueAnalyticsService(get: (url) async {
        urls.add(url);
        return AnalyticsHttpResult(200, _revenue({'customerPayment': 5}));
      });
      await service.fetchRevenue(productionHouseId: 21, contentId: 501);
      final params = Uri.parse(urls.single).queryParameters;
      expect(params.keys, ['contentId']);
    });

    test('values are never derived: a missing field stays null, not 0 or '
        'another field', () async {
      final service = MovieRevenueAnalyticsService(
          get: (_) async => AnalyticsHttpResult(200,
              _revenue({'customerPayment': 100, 'totalRevenue': 999})));
      final summary =
          (await service.fetchRevenue(productionHouseId: 1, contentId: 2)).summary!;
      expect(summary.customerPayment, 100);
      expect(summary.grossRevenue, isNull);
      expect(summary.netRevenue, isNull);
    });

    test('401 and 403 produce access messages, not data', () async {
      for (final entry in {401: 'session', 403: 'access'}.entries) {
        final service = MovieRevenueAnalyticsService(
            get: (_) async => AnalyticsHttpResult(entry.key, '{}'));
        final result =
            await service.fetchRevenue(productionHouseId: 1, contentId: 2);
        expect(result.summary, isNull);
        expect(result.error, contains(entry.value));
      }
    });

    test('movie list: only this production house\'s movies and short films, '
        'all pages, deduplicated and sorted', () async {
      final urls = <String>[];
      final service = MovieRevenueAnalyticsService(get: (url) async {
        urls.add(url);
        final q = Uri.parse(url).queryParameters;
        if (q['type'] == 'MOVIE' && q['page'] == '0') {
          return AnalyticsHttpResult(
              200,
              _contentPage([
                {'id': 2, 'title': 'Zeta'},
                {'id': 1, 'title': 'alpha'},
              ], totalPages: 2));
        }
        if (q['type'] == 'MOVIE') {
          return AnalyticsHttpResult(
              200, _contentPage([{'id': 3, 'title': 'Beta'}], totalPages: 2));
        }
        return AnalyticsHttpResult(
            200, _contentPage([{'id': 2, 'title': 'Zeta'}, {'id': 4, 'title': 'Gamma'}]));
      });

      final movies = await service.fetchOwnMovies(21);
      expect(movies.map((m) => m.title), ['alpha', 'Beta', 'Gamma', 'Zeta']);
      for (final url in urls) {
        final q = Uri.parse(url).queryParameters;
        expect(q['mediaHouseId'], '21');
        expect(['MOVIE', 'SHORT_FILM'], contains(q['type']));
      }
    });

    test('never calls an admin endpoint', () async {
      final urls = <String>[];
      final service = MovieRevenueAnalyticsService(get: (url) async {
        urls.add(url);
        return AnalyticsHttpResult(200,
            url.contains('content-revenue') ? _revenue({}) : _contentPage([]));
      });
      await service.fetchOwnMovies(21);
      await service.fetchRevenue(productionHouseId: 21, contentId: 1);
      expect(urls, isNotEmpty);
      expect(urls.where((u) => u.toLowerCase().contains('admin')), isEmpty);
    });
  });

  group('MovieRevenueAnalyticsSection', () {
    Future<void> pumpSection(
      WidgetTester tester,
      MovieRevenueAnalyticsService service,
    ) async {
      tester.view.physicalSize = const Size(1400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MovieRevenueAnalyticsSection(
              theme: ThemeData(),
              service: service,
              productionHouseIdLoader: () async => 21,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> selectMovie(WidgetTester tester, String title) async {
      // Fixed pumps: a pending request shows an endless spinner.
      await tester.tap(find.byKey(const Key('movieAnalyticsDropdown')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text(title).last);
      await tester.pump(const Duration(milliseconds: 500));
    }

    String cardText(WidgetTester tester, String label) {
      final card = find.byKey(Key('movieAnalyticsCard:$label'));
      return tester
          .widgetList<Text>(find.descendant(of: card, matching: find.byType(Text)))
          .map((t) => t.data)
          .join(' ');
    }

    testWidgets('switching movies shows only the selected movie\'s revenue, '
        'even if the previous movie\'s response arrives later', (tester) async {
      final movieA = Completer<AnalyticsHttpResult>();
      final service = MovieRevenueAnalyticsService(get: (url) {
        final q = Uri.parse(url).queryParameters;
        if (!url.contains('content-revenue')) {
          return Future.value(AnalyticsHttpResult(
              200,
              q['type'] == 'MOVIE'
                  ? _contentPage([
                      {'id': 1, 'title': 'Movie A'},
                      {'id': 2, 'title': 'Movie B'},
                    ])
                  : _contentPage([])));
        }
        if (q['contentId'] == '1') return movieA.future;
        return Future.value(AnalyticsHttpResult(200,
            _revenue({'customerPayment': 200, 'grossRevenue': 140, 'netRevenue': 126})));
      });

      await pumpSection(tester, service);
      expect(find.text('Select a movie to see its revenue.'), findsOneWidget);

      await selectMovie(tester, 'Movie A');
      await selectMovie(tester, 'Movie B');
      // Movie A's (slow) response arrives after Movie B was selected.
      movieA.complete(AnalyticsHttpResult(200,
          _revenue({'customerPayment': 100, 'grossRevenue': 70, 'netRevenue': 63})));
      await tester.pumpAndSettle();

      expect(cardText(tester, 'Customer Payment'), contains('200'));
      expect(cardText(tester, 'Gross Revenue'), contains('140'));
      expect(cardText(tester, 'Net Revenue'), contains('126'));
      expect(find.text('All time'), findsOneWidget);
    });

    testWidgets('location and age sections state the missing backend API '
        'instead of showing data', (tester) async {
      final service = MovieRevenueAnalyticsService(
          get: (url) async => AnalyticsHttpResult(200, _contentPage([])));
      await pumpSection(tester, service);
      expect(find.text('Location-wise revenue is currently unavailable.'), findsOneWidget);
      expect(find.text('Age-wise revenue is currently unavailable.'), findsOneWidget);
    });
  });
}
