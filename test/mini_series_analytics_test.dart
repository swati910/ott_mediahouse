import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/analytics/mini_series_analytics.dart';
import 'package:media_house/app/ui/pages/analytics_page/analytics_colors.dart';
import 'package:media_house/app/ui/pages/analytics_page/mini_series_analytics_section.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

Map<String, dynamic> _page(List<Map<String, dynamic>> items,
        {required int page, required int totalPages, bool? hasNext}) =>
    {
      'success': true,
      'message': 'ok',
      'data': {
        'miniSeries': items,
        'totalItems': 0,
        'totalPages': totalPages,
        'currentPage': page,
        if (hasNext != null) 'hasNext': hasNext,
      },
    };

Future<T> _withClient<T>(Future<T> Function() body,
        Future<http.Response> Function(http.Request) h) =>
    http.runWithClient(body, () => MockClient(h));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('MiniSeriesAnalyticsService', () {
    test('sums views and likes across every page of the v2 list', () async {
      final requested = <Uri>[];
      final totals = await _withClient(
        () => MiniSeriesAnalyticsService(pageSize: 2).fetchTotals(7),
        (req) async {
          requested.add(req.url);
          expect(req.url.path, endsWith('api/v2/shorts/by-media-house/7'));
          final page = int.parse(req.url.queryParameters['page']!);
          return _json(switch (page) {
            0 => _page([
                {'id': 1, 'viewCount': 10, 'likeCount': 2},
                {'id': 2, 'viewCount': 5, 'likeCount': 1},
              ], page: 0, totalPages: 2, hasNext: true),
            _ => _page([
                {'id': 3, 'viewCount': 100, 'likeCount': 40},
              ], page: 1, totalPages: 2, hasNext: false),
          });
        },
      );
      expect(requested, hasLength(2));
      expect(requested.first.queryParameters['size'], '2');
      expect(totals.seriesCount, 3);
      expect(totals.views, 115);
      expect(totals.likes, 43);
      // The list API has no purchase count: not faked.
      expect(totals.purchases, isNull);
    });

    test('pages by totalPages when hasNext is absent', () async {
      var calls = 0;
      final totals = await _withClient(
        () => MiniSeriesAnalyticsService(pageSize: 1).fetchTotals(7),
        (req) async {
          final page = int.parse(req.url.queryParameters['page']!);
          calls++;
          return _json(_page([
            {'id': page + 1, 'viewCount': 1, 'likeCount': 1}
          ], page: page, totalPages: 3));
        },
      );
      expect(calls, 3);
      expect(totals.views, 3);
    });

    test('missing fields count as absent, not zero; strings are parsed',
        () async {
      final totals = await _withClient(
        () => MiniSeriesAnalyticsService().fetchTotals(7),
        (req) async => _json(_page([
          {'id': 1, 'viewCount': '12'},
          {'id': 2, 'viewCount': null},
          {'id': 3},
        ], page: 0, totalPages: 1)),
      );
      expect(totals.seriesCount, 3);
      expect(totals.views, 12);
      expect(totals.likes, isNull);
      expect(totals.purchases, isNull);
    });

    test('a purchase count is summed if the backend provides one', () async {
      final totals = await _withClient(
        () => MiniSeriesAnalyticsService().fetchTotals(7),
        (req) async => _json(_page([
          {'id': 1, 'viewCount': 1, 'likeCount': 0, 'purchaseCount': 4},
          {'id': 2, 'viewCount': 1, 'likeCount': 0, 'purchaseCount': 6},
        ], page: 0, totalPages: 1)),
      );
      expect(totals.purchases, 10);
    });

    test('empty list gives zero series and absent metrics', () async {
      final totals = await _withClient(
        () => MiniSeriesAnalyticsService().fetchTotals(7),
        (req) async => _json(_page([], page: 0, totalPages: 0)),
      );
      expect(totals.seriesCount, 0);
      expect(totals.views, isNull);
    });

    test('falls back to the legacy list when v2 fails', () async {
      final paths = <String>[];
      final totals = await _withClient(
        () => MiniSeriesAnalyticsService().fetchTotals(7),
        (req) async {
          paths.add(req.url.path);
          if (req.url.path.contains('/v2/')) return _json({}, 500);
          return _json(_page([
            {'id': 1, 'viewCount': 9, 'likeCount': 3}
          ], page: 0, totalPages: 1));
        },
      );
      expect(paths.last, endsWith('api/shortsMaster/by-mediahouse/7'));
      expect(paths.any((p) => p.contains('/admin/')), isFalse);
      expect(totals.views, 9);
      expect(totals.likes, 3);
    });

    test('throws a user-facing error when both endpoints fail', () async {
      await expectLater(
        _withClient(() => MiniSeriesAnalyticsService().fetchTotals(7),
            (req) async => _json({}, 500)),
        throwsA(isA<MiniSeriesAnalyticsException>()),
      );
    });
  });

  group('MiniSeriesAnalyticsSection', () {
    for (final entry in {
      'light': AppTheme.lightTheme,
      'dark': AppTheme.darkTheme,
    }.entries) {
      testWidgets('renders totals and "Not available" in ${entry.key}',
          (tester) async {
        final theme = entry.value;
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MiniSeriesAnalyticsSection(
                theme: theme,
                loader: () async => const MiniSeriesAnalyticsTotals(
                    seriesCount: 2, views: 1234, likes: 56),
              ),
            ),
          ),
        ));
        expect(find.byType(CircularProgressIndicator), findsNWidgets(3));
        await tester.pumpAndSettle();

        expect(find.text('Mini-Series Views'), findsOneWidget);
        expect(find.text('1,234'), findsOneWidget);
        expect(find.text('56'), findsOneWidget);
        expect(
            find.text(MiniSeriesAnalyticsSection.notAvailable), findsOneWidget);
        expect(
            find.byTooltip(MiniSeriesAnalyticsSection.purchasesUnavailableTip),
            findsOneWidget);
        final value = tester.widget<Text>(find.text('1,234'));
        expect(value.style!.color, analyticsAccentText(theme));
        final caption = tester.widget<Text>(find.text('Mini-Series Likes'));
        expect(caption.style!.color, analyticsSecondaryText(theme));
      });

      testWidgets('shows error with retry in ${entry.key}', (tester) async {
        final theme = entry.value;
        var calls = 0;
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: MiniSeriesAnalyticsSection(
              theme: theme,
              loader: () async {
                calls++;
                if (calls == 1) {
                  throw const MiniSeriesAnalyticsException('Boom');
                }
                return const MiniSeriesAnalyticsTotals(
                    seriesCount: 1, views: 3, likes: 4, purchases: 5);
              },
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Boom'), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Boom'), findsNothing);
        expect(find.text('5'), findsOneWidget);
      });
    }
  });
}
