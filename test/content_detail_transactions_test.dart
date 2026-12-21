import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/content/content_transactions_service.dart';
import 'package:media_house/app/ui/pages/movie%20details%20page/component/MovieSalesTable.dart';
import 'package:media_house/app/ui/pages/movie%20details%20page/component/purchased_users_tab.dart'
    show formatPurchaseDate;
import 'package:media_house/data/models/response/content_transaction.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Map<String, dynamic> _txn(
  String id,
  int movieId, {
  int? dateFrom,
  String status = 'COMPLETED',
  Map<String, dynamic> extra = const {},
}) =>
    {
      'transactionId': id,
      'movieId': movieId,
      'movieTitle': 'Movie $movieId',
      'dateFrom': dateFrom,
      'dateTo': null,
      'status': status,
      'customerPayment': 118.0,
      'baseAmount': 100.0,
      'gstAmount': 18.0,
      'gatewayFee': 2.0,
      'netRevenue': 98.0,
      'mediaHouseRevenueShare': 68.6,
      'adminRevenueShare': 29.4,
      ...extra,
    };

const _houseId = 5;
final _jan = DateTime(2025, 1, 10).millisecondsSinceEpoch;
final _feb = DateTime(2025, 2, 10).millisecondsSinceEpoch;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ContentTransaction parsing', () {
    test('maps the existing MovieTransaction fields', () {
      final t = ContentTransaction.fromJson(_txn('T1', 7, dateFrom: _jan));
      expect(t.transactionId, 'T1');
      expect(t.contentId, 7);
      expect(t.amount, 118.0);
      expect(t.productionHouseShare, 68.6);
      expect(t.platformShare, 29.4);
      expect(t.status, 'COMPLETED');
      expect(t.date, DateTime.fromMillisecondsSinceEpoch(_jan));
      // Customer fields are absent in the documented shape: never invented.
      expect(t.customerLabel, isNull);
      expect(t.customerContact, isNull);
    });

    test('reads tolerant content/customer/date keys when present', () {
      final t = ContentTransaction.fromJson({
        'transactionId': 'T2',
        'contentId': '9',
        'userName': 'Asha',
        'email': 'asha@example.com',
        'createdAt': '2025-03-01T10:00:00Z',
      });
      expect(t.contentId, 9);
      expect(t.customerLabel, 'Asha');
      expect(t.customerContact, 'asha@example.com');
      expect(t.date!.toUtc(), DateTime.utc(2025, 3, 1, 10));
      expect(t.amount, isNull);

      final byId = ContentTransaction.fromJson({'userId': 42, 'movieId': 1});
      expect(byId.customerLabel, 'User #42');
    });

    test('listFromBody accepts list and paged shapes', () {
      expect(
          ContentTransaction.listFromBody({
            'data': [_txn('A', 1)]
          }).single.transactionId,
          'A');
      expect(
          ContentTransaction.listFromBody({
            'data': {
              'content': [_txn('B', 1)]
            }
          }).single.transactionId,
          'B');
      expect(ContentTransaction.listFromBody({'data': null}), isEmpty);
      expect(ContentTransaction.listFromBody('oops'), isEmpty);
    });

    test('parseFlexibleDate handles seconds, millis, ISO and junk', () {
      expect(parseFlexibleDate(1700000000),
          DateTime.fromMillisecondsSinceEpoch(1700000000000));
      expect(parseFlexibleDate('1700000000000'),
          DateTime.fromMillisecondsSinceEpoch(1700000000000));
      expect(parseFlexibleDate('2025-01-02')!.year, 2025);
      expect(parseFlexibleDate('not a date'), isNull);
      expect(parseFlexibleDate(0), isNull);
      expect(parseFlexibleDate(null), isNull);
    });

    test('formatPurchaseDate formats or passes through', () {
      expect(formatPurchaseDate(null), '—');
      expect(formatPurchaseDate('  '), '—');
      expect(formatPurchaseDate('yesterday'), 'yesterday');
      expect(formatPurchaseDate('2025-01-02T00:00:00'), contains('2025'));
    });
  });

  group('ContentTransactionsService', () {
    test('calls the production-house endpoint and filters to the content',
        () async {
      final urls = <Uri>[];
      final client = MockClient((r) async {
        urls.add(r.url);
        return _json({
          'success': true,
          'data': [
            _txn('OLD', 7, dateFrom: _jan),
            _txn('OTHER', 8, dateFrom: _feb),
            _txn('NEW', 7, dateFrom: _feb),
          ],
        });
      });
      final result = await http.runWithClient(
        () => ContentTransactionsService()
            .fetchForContent(productionHouseId: _houseId, contentId: 7),
        () => client,
      );
      expect(result.hasError, isFalse);
      expect(result.items.map((t) => t.transactionId), ['NEW', 'OLD']);
      expect(urls.single.path,
          endsWith('/api/v2/user/movie-transactions-by-media-house/$_houseId'));
      expect(urls.single.path, isNot(contains('/admin/')));
    });

    test('passes the date range', () async {
      Uri? url;
      final client = MockClient((r) async {
        url = r.url;
        return _json({'data': []});
      });
      await http.runWithClient(
        () => ContentTransactionsService().fetchForContent(
            productionHouseId: _houseId,
            contentId: 7,
            startDate: '2025-01-01',
            endDate: '2025-01-31'),
        () => client,
      );
      expect(url!.queryParameters,
          {'startDate': '2025-01-01', 'endDate': '2025-01-31'});
    });

    test('returns an error for HTTP failures and invalid bodies', () async {
      final failing = MockClient((r) async => _json({'message': 'Boom'}, 500));
      final r1 = await http.runWithClient(
        () => ContentTransactionsService()
            .fetchForContent(productionHouseId: _houseId, contentId: 7),
        () => failing,
      );
      expect(r1.error, 'Boom');

      final invalid = MockClient((r) async => http.Response('<html>', 200));
      final r2 = await http.runWithClient(
        () => ContentTransactionsService()
            .fetchForContent(productionHouseId: _houseId, contentId: 7),
        () => invalid,
      );
      expect(r2.hasError, isTrue);

      final r3 = await ContentTransactionsService()
          .fetchForContent(productionHouseId: 0, contentId: 7);
      expect(r3.hasError, isTrue);
    });
  });

  group('MovieSalesTable widget', () {
    Future<void> pump(
      WidgetTester tester, {
      required int contentId,
      required bool dark,
      Size size = const Size(1400, 1000),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MovieSalesTable(
              contentId: contentId,
              theme: theme,
              productionHouseIdLoader: () async => _houseId,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    final records = [
      for (var i = 0; i < 12; i++)
        _txn('TX$i', 7, dateFrom: _jan + i * 60000, extra: {'userName': 'U$i'}),
      _txn('FOREIGN', 8, dateFrom: _feb),
    ];

    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets('desktop table with pagination ($mode)', (tester) async {
        final client = MockClient((r) async => _json({'data': records}));
        await http.runWithClient(() async {
          await pump(tester, contentId: 7, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.byType(DataTable), findsOneWidget);
          expect(find.text('TX11'), findsOneWidget); // newest first
          expect(find.text('FOREIGN'), findsNothing);
          expect(find.text('Showing 1–10 of 12'), findsOneWidget);
          await tester.tap(find.byKey(const Key('contentTransactionsNext')));
          await tester.pumpAndSettle();
          expect(find.text('Showing 11–12 of 12'), findsOneWidget);
          expect(find.text('TX0'), findsOneWidget);
        }, () => client);
      });

      testWidgets('mobile cards without overflow ($mode)', (tester) async {
        final client = MockClient((r) async => _json({'data': records}));
        await http.runWithClient(() async {
          await pump(tester,
              contentId: 7, dark: dark, size: const Size(360, 2400));
          expect(tester.takeException(), isNull);
          expect(find.byType(DataTable), findsNothing);
          expect(find.text('TX11'), findsOneWidget);
          expect(find.byType(TransactionStatusChip), findsNWidgets(10));
        }, () => client);
      });

      testWidgets('empty state ($mode)', (tester) async {
        final client = MockClient((r) async => _json({
              'data': [_txn('FOREIGN', 8)]
            }));
        await http.runWithClient(() async {
          await pump(tester, contentId: 7, dark: dark);
          expect(find.byKey(const Key('contentTransactionsEmpty')),
              findsOneWidget);
        }, () => client);
      });

      testWidgets('error state with retry ($mode)', (tester) async {
        var calls = 0;
        final client = MockClient((r) async {
          calls++;
          return calls == 1
              ? _json({'message': 'Server down'}, 500)
              : _json({'data': records});
        });
        await http.runWithClient(() async {
          await pump(tester, contentId: 7, dark: dark);
          expect(find.byKey(const Key('contentTransactionsError')),
              findsOneWidget);
          expect(find.text('Server down'), findsOneWidget);
          await tester.tap(find.text('Retry'));
          await tester.pumpAndSettle();
          expect(find.text('TX11'), findsOneWidget);
        }, () => client);
      });
    }

    testWidgets('switching content reloads the right records', (tester) async {
      final client = MockClient((r) async => _json({
            'data': [_txn('SEVEN', 7), _txn('EIGHT', 8)]
          }));
      await http.runWithClient(() async {
        await pump(tester, contentId: 7, dark: false);
        expect(find.text('SEVEN'), findsOneWidget);
        expect(find.text('EIGHT'), findsNothing);
        await pump(tester, contentId: 8, dark: false);
        expect(find.text('EIGHT'), findsOneWidget);
        expect(find.text('SEVEN'), findsNothing);
      }, () => client);
    });

    testWidgets('missing production house shows an error, no request',
        (tester) async {
      var calls = 0;
      final client = MockClient((r) async {
        calls++;
        return _json({'data': []});
      });
      await http.runWithClient(() async {
        final theme = AppTheme.lightTheme;
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: MovieSalesTable(
              contentId: 7,
              theme: theme,
              productionHouseIdLoader: () async => null,
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(
            find.byKey(const Key('contentTransactionsError')), findsOneWidget);
        expect(calls, 0);
      }, () => client);
    });
  });
}
