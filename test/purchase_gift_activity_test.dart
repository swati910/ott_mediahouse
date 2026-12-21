import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/analytics/movie_purchase_activity_service.dart';
import 'package:media_house/app/core/analytics/movie_revenue_analytics_service.dart';
import 'package:media_house/app/ui/pages/movie%20details%20page/component/purchase_gift_activity_tab.dart';
import 'package:media_house/data/models/response/movie_purchase_activity.dart';
import 'package:media_house/domain/entities/content.dart';

const _testEndpoints = PurchaseActivityEndpoints(
  directPurchases: _direct,
  giftPurchases: _gifts,
  giftClaims: _claims,
);
String _direct(int ph, int movie) => 'https://ph.test/ph/$ph/movies/$movie/buyers';
String _gifts(int ph, int movie) =>
    'https://ph.test/ph/$ph/movies/$movie/gift-purchasers';
String _claims(int ph, int movie) =>
    'https://ph.test/ph/$ph/movies/$movie/gift-claims';

String _page(List<Map<String, dynamic>> items,
        {int total = -1, int pages = 1, Map<String, num>? summary}) =>
    jsonEncode({
      'success': true,
      'data': {
        'content': items,
        'totalElements': total < 0 ? items.length : total,
        'totalPages': pages,
        'number': 0,
        'size': 20,
        if (summary != null) 'summary': summary,
      },
    });

final _batch = {
  'purchaser': {
    'userId': 7,
    'name': 'Asha',
    'email': 'asha@example.com',
    'mobile': '900'
  },
  'giftTransactionId': 'GT-1',
  'giftCode': 'GIFT5',
  'giftPurchaseDate': '2026-11-01T10:00:00Z',
  'giftCount': 5,
  'giftPurchasePrice': 99,
  'totalPaid': 495,
  'currentMoviePrice': 149,
  'claimedGifts': 2,
  'remainingGifts': 3,
  'giftStatus': 'PARTIALLY_CLAIMED',
  'paymentStatus': 'LEGACY_UNVERIFIED',
  'recipients': [
    {
      'claimId': 'C1',
      'userId': 11,
      'name': 'Ravi',
      'claimDate': '2026-11-02T10:00:00Z',
      'claimStatus': 'CLAIMED'
    },
    {
      'claimId': 'C2',
      'userId': 12,
      'name': 'Meena',
      'claimDate': '2026-11-03T10:00:00Z',
      'claimStatus': 'CLAIMED'
    },
  ],
};

void main() {
  group('service', () {
    test('default (no Production House endpoints yet): every report is '
        'unavailable and no request is made', () async {
      final urls = <String>[];
      final service = MoviePurchaseActivityService(get: (u) async {
        urls.add(u);
        return const AnalyticsHttpResult(200, '{}');
      });
      for (final r in PurchaseActivityReport.values) {
        expect(service.isAvailable(r), isFalse);
      }
      final result =
          await service.directPurchases(21, 501, const ActivityQuery());
      expect(result.kind, ActivityResultKind.unavailable);
      expect(urls, isEmpty);
    });

    test('requests are scoped to the production house and movie, with '
        'documented params only', () async {
      final urls = <String>[];
      final service = MoviePurchaseActivityService(
        endpoints: _testEndpoints,
        get: (u) async {
          urls.add(u);
          return AnalyticsHttpResult(200, _page([]));
        },
      );
      const q = ActivityQuery(
        size: 500,
        search: ' asha ',
        status: 'CLAIMED',
        purchaserId: '7',
        fromDate: '2026-11-01',
        toDate: '2026-11-04',
      );
      await service.directPurchases(21, 501, q);
      await service.giftPurchases(21, 501, q);

      final direct = Uri.parse(urls[0]);
      expect(direct.path, '/ph/21/movies/501/buyers');
      expect(direct.queryParameters, {
        'page': '0',
        'size': '200', // capped at the documented maximum
        'search': 'asha',
        'status': 'CLAIMED',
        'fromDate': '2026-11-01',
        'toDate': '2026-11-04',
      });
      // Purchaser ID filters only the gift reports.
      expect(Uri.parse(urls[1]).queryParameters['purchaserId'], '7');
      expect(urls.where((u) => u.contains('/admin/')), isEmpty);
    });

    test('401 / 403 / 404 / 500 map to messages, not data', () async {
      for (final entry in {
        401: 'session',
        403: 'access',
        404: 'not found',
        500: 'server',
      }.entries) {
        final service = MoviePurchaseActivityService(
          endpoints: _testEndpoints,
          get: (_) async => AnalyticsHttpResult(entry.key, '{}'),
        );
        final r = await service.giftClaims(21, 501, const ActivityQuery());
        expect(r.kind, ActivityResultKind.failure);
        expect(r.error, contains(entry.value));
      }
    });
  });

  group('models', () {
    test('a gift batch keeps purchaser, counts, historical and current price '
        'and statuses exactly as returned', () {
      final b = GiftPurchaseBatch.fromJson(_batch);
      expect(b.purchaser.name, 'Asha');
      expect(b.giftCount, 5);
      expect(b.pricePerGift, 99);
      expect(b.totalPaid, 495);
      expect(b.currentMoviePrice, 149);
      expect(b.giftStatus, 'PARTIALLY_CLAIMED');
      expect(b.paymentStatus, 'LEGACY_UNVERIFIED');
      expect(b.recipients.map((r) => r.user.name), ['Ravi', 'Meena']);
    });

    test('claims flatten to one row per claim without duplicates', () {
      final b = GiftPurchaseBatch.fromJson(_batch);
      final rows = GiftClaimRow.flatten([b, b]);
      expect(rows.map((r) => r.recipient.claimId), ['C1', 'C2']);
      expect(rows.every((r) => r.batch.purchaser.name == 'Asha'), isTrue);
    });

    test('missing payment method stays null (shown as Not Available)', () {
      final r = DirectPurchaseRecord.fromJson(
          {'userId': 1, 'name': 'A', 'purchaseAmount': 149, 'paymentMethod': null});
      expect(r.paymentMethod, isNull);
      expect(r.amount, 149);
    });
  });

  group('tab', () {
    Future<void> pump(WidgetTester tester, MoviePurchaseActivityService s) async {
      tester.view.physicalSize = const Size(1600, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PurchaseGiftActivityTab(
              movie: Content(id: 501, title: 'Movie A'),
              theme: ThemeData(),
              service: s,
              productionHouseIdLoader: () async => 21,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('without Production House endpoints it explains the backend '
        'dependency and loads nothing', (tester) async {
      var calls = 0;
      await pump(
          tester,
          MoviePurchaseActivityService(get: (_) async {
            calls++;
            return const AnalyticsHttpResult(200, '{}');
          }));
      expect(find.byKey(const Key('purchaseActivityPendingApi')), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('direct purchases, gift purchases with recipients, and claims '
        'stay separate', (tester) async {
      final service = MoviePurchaseActivityService(
        endpoints: _testEndpoints,
        get: (url) async {
          if (url.contains('/buyers')) {
            return AnalyticsHttpResult(
                200,
                _page([
                  {'userId': 3, 'name': 'Direct Dev', 'purchaseAmount': 149,
                   'transactionId': 'TX9', 'status': 'SUCCESS'}
                ], total: 42));
          }
          if (url.contains('/gift-purchasers')) {
            return AnalyticsHttpResult(
                200,
                _page([
                  _batch,
                  {..._batch, 'giftTransactionId': 'GT-2', 'giftCode': 'GIFT0',
                   'giftStatus': 'PURCHASED', 'recipients': []},
                ], summary: {'totalGiftsClaimed': 2, 'totalRemainingGifts': 3}));
          }
          return AnalyticsHttpResult(200, _page([_batch]));
        },
      );
      await pump(tester, service);

      // Summary cards come from backend totals.
      String card(String label) => tester
          .widgetList<Text>(find.descendant(
              of: find.byKey(Key('purchaseActivityCard:$label')),
              matching: find.byType(Text)))
          .map((t) => t.data)
          .join(' ');
      expect(card('Total Direct Purchases'), contains('42'));
      expect(card('Total Gift Purchases'), contains('2'));
      expect(card('Total Gifts Claimed'), contains('2'));
      expect(card('Remaining Unclaimed Gifts'), contains('3'));

      // Direct purchases: payment method missing -> Not Available.
      expect(find.text('Direct Dev'), findsOneWidget);
      expect(find.text('Not Available'), findsWidgets);

      // Gift purchases: one row per batch, recipients only in details.
      await tester.tap(find.byKey(const Key('purchaseActivityTab:Gift Purchases')));
      await tester.pumpAndSettle();
      expect(find.text('GT-1'), findsOneWidget);
      expect(find.text('GT-2'), findsOneWidget);
      expect(find.text('Ravi'), findsNothing);
      await tester.ensureVisible(find.text('View Details').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Details').first);
      await tester.pumpAndSettle();
      expect(find.text('Ravi'), findsOneWidget);
      expect(find.text('Meena'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('View Details').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Details').last);
      await tester.pumpAndSettle();
      expect(find.text('No gifts have been claimed yet.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Gift claims: one row per recipient, purchaser shown separately.
      await tester.tap(find.byKey(const Key('purchaseActivityTab:Gift Claims')));
      await tester.pumpAndSettle();
      expect(find.text('Ravi'), findsOneWidget);
      expect(find.text('Meena'), findsOneWidget);
      expect(find.text('Asha'), findsNWidgets(2)); // purchaser on each claim row
    });

    testWidgets('a 403 shows the access message with Retry', (tester) async {
      await pump(
          tester,
          MoviePurchaseActivityService(
            endpoints: _testEndpoints,
            get: (_) async => const AnalyticsHttpResult(403, '{}'),
          ));
      expect(find.textContaining('do not have access'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
