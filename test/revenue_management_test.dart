import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/revenue/production_house_revenue_service.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:media_house/app/ui/pages/revenue_management_page/revenue_excel_export.dart';
import 'package:media_house/app/ui/pages/revenue_management_page/revenue_management_page.dart';
import 'package:media_house/app/ui/pages/revenue_management_page/revenue_report_controller.dart';
import 'package:media_house/app/ui/pages/revenue_management_page/revenue_widgets.dart';
import 'package:media_house/data/models/response/production_house_revenue.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------- fixtures
// Shapes follow the backend admin revenue API (see ott_admin tests),
// including the platform / promoter keys this portal must ignore.

const _houseId = 123;
const _otherHouseId = 124;

Map<String, dynamic> _promoter(String level) => {
      'level': level,
      'ratePercent': 1.0,
      'promoterCount': 2,
      'gross': 11.1111,
      'final': 9.9999,
    };

Map<String, dynamic> _row({
  int contentId = 16,
  String title = 'Dharau',
  String category = 'Movie',
  Object? productionHouseId = _houseId,
  Map<String, dynamic> extra = const {},
}) =>
    {
      'contentId': contentId,
      'contentCode': 'MOV-$contentId',
      'contentTitle': title,
      'contentCategory': category,
      'productionHouseId': productionHouseId,
      'productionHouse': 'Hindchitra Films',
      'currency': 'INR',
      'catalogPrice': 69.0,
      'directPurchasesCount': 32,
      'directPurchaseAmount': 2140.0,
      'giftedCountUnits': 155,
      'giftOrdersCount': 6,
      'giftPurchaseAmount': 291.0,
      'giftsRedeemed': 12,
      'totalPurchaseCountTxs': 38,
      'totalPurchaseCountTxsFormula': '32 + 6 = 38',
      'totalCustomerRevenue': 2431.0,
      'gstPercent': 18.0,
      'baseAmount': 2060.1695,
      'baseAmountFormula': '2431.0000 / 1.18 = 2060.1695',
      'includedGst18': 370.8305,
      'gatewayFeePercent': 2.0,
      'gatewayFee2': 48.62,
      'netRevenue': 2011.5495,
      'productionSharePercent': 70.0,
      'productionGross70': 1408.0846,
      'productionPayoutPercent': 2.0,
      'productionPayout2': 28.1617,
      'productionAfterPayout': 1379.923,
      'productionTdsPercent': 10.0,
      'productionTds10': 137.9923,
      'productionHouseFinal': 1241.9307,
      'productionHouseFinalFormula': '1379.9230 - 137.9923 = 1241.9307',
      'platformSharePercent': 30.0,
      'platformGross30': 603.4648,
      'platformGross30Formula': '2011.5495 × 30%',
      'nationalPromoterCommission': 7.7777,
      'nationalPromoterCount': 3,
      'promoters': [_promoter('National'), _promoter('State')],
      'totalPromoterGross': 5.5555,
      'totalPromoterFinal': 4.4444,
      'totalPromoterCommission': 6.6666,
      'platformFinal': 603.4648,
      'platformFinalFormula': '603.4648 - 0.0000 = 603.4648',
      'discountsCoupons': 10.5,
      'dbSettledStoredRevenue': 1629.68,
      'auditPricingFormulaNotes': 'AUDIT NOTES',
      ...extra,
    };

Map<String, dynamic> _summary() => {
      'directPurchasesCount': 32,
      'directPurchaseAmount': 2140.0,
      'giftOrdersCount': 6,
      'giftPurchaseAmount': 291.0,
      'totalPurchaseCountTxs': 38,
      'totalCustomerRevenue': 2431.0,
      'baseAmount': 2060.1695,
      'includedGst18': 370.8305,
      'gatewayFee2': 48.62,
      'netRevenue': 2011.5495,
      'productionGross70': 1408.0846,
      'productionPayout2': 28.1617,
      'productionTds10': 137.9923,
      'productionHouseFinal': 1241.9307,
      'platformGross30': 603.4648,
      'totalPromoterCommission': 0.0,
      'platformFinal': 603.4648,
    };

Map<String, dynamic> _group({
  Object? id = _houseId,
  List<Map<String, dynamic>>? content,
}) =>
    {
      'productionHouseId': id,
      'productionHouse': 'Hindchitra Films',
      'summary': _summary(),
      'content': content ?? [_row()],
    };

Map<String, dynamic> _report(List<Map<String, dynamic>> groups) => {
      'fromDate': '2026-11-01',
      'toDate': '2026-11-27',
      'currency': 'INR',
      'productionHouses': groups,
    };

/// by-content-type shape built from by-production-house house groups: one
/// type group per content type, each holding the house entries' rows of
/// that type (`{groups: [{contentType, summary, productionHouses: [...]}]}`).
Map<String, dynamic> _typeReport(List<Map<String, dynamic>> houseGroups) {
  final byType = <String, List<Map<String, dynamic>>>{};
  for (final h in houseGroups) {
    final rowsByType = <String, List<dynamic>>{};
    for (final r in (h['content'] as List)) {
      final type = RevenueContentType.fromCategory(
              (r as Map)['contentCategory'] as String?) ??
          'MOVIE';
      rowsByType.putIfAbsent(type, () => []).add(r);
    }
    rowsByType.forEach((type, rows) {
      byType.putIfAbsent(type, () => []).add({...h, 'content': rows});
    });
  }
  return {
    'fromDate': '2026-11-01',
    'toDate': '2026-11-27',
    'currency': 'INR',
    'groups': [
      for (final e in byType.entries)
        {
          'contentType': e.key,
          'summary': _summary(),
          'productionHouses': e.value
        }
    ],
  };
}

/// Answers by-production-house with [houseGroups] and by-content-type with
/// the same data in by-content-type shape.
http.Response Function(Uri) _both(List<Map<String, dynamic>> houseGroups) =>
    (u) => u.path.endsWith('/by-content-type')
        ? _json(_typeReport(houseGroups))
        : _json(_report(houseGroups));

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Fake GET that records URLs.
class _Backend {
  _Backend(this.handler);
  final http.Response Function(Uri url) handler;
  final calls = <Uri>[];

  Future<http.Response> get(String url) async {
    final uri = Uri.parse(url);
    // by-content-type is only ever called with the session production house.
    if (uri.path.endsWith('/by-content-type')) {
      expect(uri.queryParameters['productionHouseId'], '$_houseId');
    }
    calls.add(uri);
    return handler(uri);
  }

  List<Uri> get reportCalls =>
      calls.where((u) => u.path.endsWith('/by-production-house')).toList();
  List<Uri> get typeCalls =>
      calls.where((u) => u.path.endsWith('/by-content-type')).toList();
  List<Uri> get contentCalls =>
      calls.where((u) => u.path.contains('/by-content/')).toList();
}

ProductionHouseRevenueService _service(_Backend b,
        {int? sessionId = _houseId}) =>
    ProductionHouseRevenueService(
      get: b.get,
      sessionIdLoader: () async => sessionId,
    );

DateTime _clock() => DateTime(2026, 11, 27, 15, 30);

const _platformTexts = ['603.4648', '1,629.68', 'AUDIT NOTES', 'Platform'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // ------------------------------------------------------------------ models
  group('models', () {
    test('parses the admin-shaped report, unwrapping {data: ...}', () {
      final raw = PhRevenueRawReport.fromJson({
        'success': true,
        'data': _report([_group()])
      });
      expect(raw.fromDate, '2026-11-01');
      expect(raw.currency, 'INR');
      final g = raw.groups.single;
      expect(g.productionHouseId, _houseId);
      expect(g.summary.productionHouseFinal, 1241.9307);
      final r = g.content.single;
      expect(r.contentTitle, 'Dharau');
      expect(r.apiContentType, 'MOVIE');
      expect(r.figures.gstPercent, 18.0);
      expect(r.figures.productionTds10, 137.9923);
      expect(r.figures.discountsCoupons, 10.5);
      expect(r.figures.productionHouseFinalFormula, contains('1241.9307'));
    });

    test('tolerates strings and preserves 4-decimal values', () {
      final r = PhRevenueContentRow.fromJson(_row(extra: {
        'contentId': '16',
        'productionHouseId': '123',
        'directPurchasesCount': '32',
        'totalPurchaseCountTxs': 38.0,
        'totalCustomerRevenue': '1234.5678',
        'netRevenue': 1234.5678,
        'baseAmount': 'not-a-number',
      }));
      expect(r.contentId, 16);
      expect(r.productionHouseId, 123);
      expect(r.figures.directPurchasesCount, 32);
      expect(r.figures.totalPurchaseCountTxs, 38);
      expect(r.figures.totalCustomerRevenue, 1234.5678);
      expect(r.figures.netRevenue, 1234.5678);
      expect(r.figures.baseAmount, isNull);
      expect(
          formatRevenueAmount(r.figures.totalCustomerRevenue), '₹1,234.5678');
    });

    test('platform and promoter keys are never read', () {
      final f = PhRevenueFigures.fromJson({
        'platformSharePercent': 30.0,
        'platformGross30': 603.4648,
        'platformFinal': 603.4648,
        'promoters': [_promoter('National')],
        'totalPromoterFinal': 1.0,
        'nationalPromoterCommission': 1.0,
        'dbSettledStoredRevenue': 1.0,
        'auditPricingFormulaNotes': 'x',
      });
      expect(f.hasAnyValue, isFalse);
      final sections = buildRevenueSections(f);
      expect(sections, isEmpty);
    });

    test('content type mapping', () {
      expect(RevenueContentType.fromCategory('Short Film'), 'SHORT_FILM');
      expect(RevenueContentType.fromCategory('Mini-Series'), 'MINI_SERIES');
      expect(RevenueContentType.fromCategory('Vertical Drama'), 'SHORTS');
      expect(RevenueContentType.fromCategory('SERIES'), 'SERIES');
      expect(RevenueContentType.fromCategory('Podcast'), isNull);
    });

    test('summary discounts fall back to the sum of rows and say so', () {
      final report = ProductionHouseRevenueService.verifyReport(
        PhRevenueRawReport.fromJson(_report([
          _group(content: [
            _row(),
            _row(contentId: 17, extra: {'discountsCoupons': 1.25})
          ])
        ])),
        _houseId,
      );
      expect(report.discountsCoupons!.value, 11.75);
      expect(report.discountsCoupons!.fromRows, isTrue);
      final labels = buildRevenueSections(report.summary,
              discounts: report.discountsCoupons)
          .expand((s) => s.lines)
          .map((l) => l.label);
      expect(labels, contains('Discounts / Coupons (sum of content rows)'));
    });

    test('labels use returned percentages, values are not recomputed', () {
      final f = PhRevenueFigures.fromJson(_row(extra: {'gstPercent': 12.5}));
      final lines = {
        for (final l in buildRevenueSections(f).expand((s) => s.lines)) l.id: l
      };
      expect(lines['includedGst18']!.label, 'Included GST (12.5%)');
      expect(lines['includedGst18']!.value, '₹370.8305');
      expect(lines['gatewayFee2']!.label, 'Gateway Fee (2%)');
      expect(lines['productionHouseFinal']!.highlight, isTrue);
      // Missing percentages -> plain label.
      final bare = buildRevenueSections(PhRevenueFigures.fromJson(_summary()))
          .expand((s) => s.lines)
          .firstWhere((l) => l.id == 'includedGst18');
      expect(bare.label, 'Included GST');
    });
  });

  // ----------------------------------------------------------------- service
  group('service', () {
    test(
        'by-production-house always carries the session id (default HTTP '
        'GET with auth header, session read from preferences)', () async {
      SharedPreferences.setMockInitialValues({
        'MediaHouse': jsonEncode({'id': _houseId, 'mediaHouseName': 'H'}),
        'accessToken': 'tok-1',
      });
      final requests = <http.Request>[];
      final client = MockClient((r) async {
        requests.add(r);
        return _json({
          'success': true,
          'data': _report([_group()])
        });
      });
      final report = await http.runWithClient(
        () => ProductionHouseRevenueService().fetchReport(
          fromDate: DateTime(2026, 11, 1),
          toDate: DateTime(2026, 11, 27),
          contentType: 'MOVIE',
        ),
        () => client,
      );
      final r = requests.single;
      expect(r.method, 'GET');
      expect(r.url.path, '/ott/api/admin/revenue/by-production-house');
      expect(r.url.queryParameters, {
        'fromDate': '2026-11-01',
        'toDate': '2026-11-27',
        'productionHouseId': '$_houseId',
        'contentType': 'MOVIE',
      });
      expect(r.headers['Authorization'], 'Bearer tok-1');
      expect(r.headers['accept'], '*/*'); // same as the Admin Portal
      expect(report.productionHouseId, _houseId);
      expect(report.content.single.displayTitle, 'Dharau');
    });

    test('omits unset filters but never the production house id', () async {
      final b = _Backend((_) => _json(_report([_group()])));
      await _service(b).fetchReport();
      expect(b.calls.single.queryParameters, {'productionHouseId': '123'});
    });

    test('no session id -> error and no request', () async {
      for (final id in [null, 0]) {
        final b = _Backend((_) => _json(_report([_group()])));
        await expectLater(
          _service(b, sessionId: id).fetchReport(),
          throwsA(isA<ProductionHouseRevenueException>()
              .having((e) => e.kind, 'kind', RevenueErrorKind.session)),
        );
        expect(b.calls, isEmpty);
      }
    });

    test('no session in preferences -> no HTTP request at all', () async {
      var calls = 0;
      final client = MockClient((r) async {
        calls++;
        return _json(_report([_group()]));
      });
      await expectLater(
        http.runWithClient(
            () => ProductionHouseRevenueService().fetchReport(), () => client),
        throwsA(isA<ProductionHouseRevenueException>()),
      );
      expect(calls, 0);
    });

    test('rejects a response with another house\'s group', () async {
      final b = _Backend(
          (_) => _json(_report([_group(), _group(id: _otherHouseId)])));
      await expectLater(
        _service(b).fetchReport(),
        throwsA(isA<ProductionHouseRevenueException>()
            .having((e) => e.kind, 'kind', RevenueErrorKind.ownership)
            .having((e) => e.message, 'message',
                ProductionHouseRevenueService.foreignDataMessage)),
      );
    });

    test('rejects a response with another house\'s content row', () async {
      final b = _Backend((_) => _json(_report([
            _group(content: [_row(), _row(productionHouseId: _otherHouseId)])
          ])));
      await expectLater(
        _service(b).fetchReport(),
        throwsA(isA<ProductionHouseRevenueException>()
            .having((e) => e.kind, 'kind', RevenueErrorKind.ownership)),
      );
    });

    test('accepts a single group without id; keeps only the own group',
        () async {
      final single = _Backend((_) => _json(_report([
            _group(id: null, content: [_row(productionHouseId: null)])
          ])));
      final r1 = await _service(single).fetchReport();
      expect(r1.content, hasLength(1));

      final mixed = _Backend((_) => _json(_report([
            _group(id: null, content: [_row(contentId: 99, title: 'Unknown')]),
            _group(),
          ])));
      final r2 = await _service(mixed).fetchReport();
      expect(r2.content.map((r) => r.contentTitle), ['Dharau']);

      final ambiguous = _Backend((_) => _json(_report([
            _group(id: null, content: []),
            _group(id: null, content: []),
          ])));
      await expectLater(
          _service(ambiguous).fetchReport(), throwsA(isA<Exception>()));
    });

    test('by-content uses contentId + contentType and verifies ownership',
        () async {
      final b = _Backend((_) => _json({'success': true, 'data': _row()}));
      final row = await _service(b).fetchContent(
        contentId: 16,
        contentType: 'MOVIE',
        fromDate: DateTime(2026, 11, 1),
        toDate: DateTime(2026, 11, 27),
      );
      expect(b.calls.single.path, '/ott/api/admin/revenue/by-content/16');
      expect(b.calls.single.queryParameters, {
        'contentType': 'MOVIE',
        'fromDate': '2026-11-01',
        'toDate': '2026-11-27',
      });
      expect(row.figures.productionHouseFinal, 1241.9307);

      final foreign =
          _Backend((_) => _json(_row(productionHouseId: _otherHouseId)));
      await expectLater(
        _service(foreign).fetchContent(contentId: 16, contentType: 'MOVIE'),
        throwsA(isA<ProductionHouseRevenueException>()
            .having((e) => e.kind, 'kind', RevenueErrorKind.ownership)),
      );

      final noSession = _Backend((_) => _json(_row()));
      await expectLater(
        _service(noSession, sessionId: null)
            .fetchContent(contentId: 16, contentType: 'MOVIE'),
        throwsA(isA<ProductionHouseRevenueException>()),
      );
      expect(noSession.calls, isEmpty);
    });

    test('HTTP errors, success:false, invalid body and timeout', () async {
      Future<ProductionHouseRevenueException> error(_Backend b) async {
        try {
          await _service(b).fetchReport();
        } on ProductionHouseRevenueException catch (e) {
          return e;
        }
        fail('expected an exception');
      }

      final forbidden =
          await error(_Backend((_) => _json({'message': 'Admins only'}, 403)));
      expect(forbidden.statusCode, 403);
      expect(forbidden.message, contains('Admins only'));

      final failed = await error(
          _Backend((_) => _json({'success': false, 'message': 'Bad range'})));
      expect(failed.message, 'Bad range');

      final invalid =
          await error(_Backend((_) => http.Response('<html>', 200)));
      expect(invalid.kind, RevenueErrorKind.invalid);

      final slow = ProductionHouseRevenueService(
        get: (_) async => throw TimeoutException('slow'),
        sessionIdLoader: () async => _houseId,
      );
      await expectLater(
        slow.fetchReport(),
        throwsA(isA<ProductionHouseRevenueException>()
            .having((e) => e.kind, 'kind', RevenueErrorKind.timeout)),
      );
    });

    test('debug logs never contain the token', () {
      final masked = ProductionHouseRevenueService.maskAuthorization(
          'Bearer eyJhbGciOiJIUzI1NiJ9.secret.payload');
      expect(masked, 'Bearer ***(35 chars)');
      expect(masked, isNot(contains('eyJ')));
    });

    test('403 and 5xx get distinct, explicit messages', () {
      final forbidden =
          ProductionHouseRevenueService.statusMessage(403, 'Access Denied');
      expect(forbidden, contains('HTTP 403'));
      expect(forbidden, contains('Access Denied'));
      expect(ProductionHouseRevenueService.statusMessage(500, null),
          contains('HTTP 500'));
      expect(ProductionHouseRevenueService.statusMessage(401, null),
          contains('sign in again'));
    });

    group('by-content-type (API 1)', () {
      test('sends the session id + content type; rows carry the group type',
          () async {
        final b = _Backend((_) => _json(_typeReport([
              _group(content: [
                _row(contentId: 5, title: 'Yeshu', category: 'Mini Series'),
              ])
            ])));
        final r = await _service(b).fetchByContentType(
          fromDate: DateTime(2026, 11, 1),
          toDate: DateTime(2026, 11, 27),
          contentType: 'MINI_SERIES',
        );
        expect(b.calls.single.path, '/ott/api/admin/revenue/by-content-type');
        expect(b.calls.single.queryParameters, {
          'fromDate': '2026-11-01',
          'toDate': '2026-11-27',
          'contentType': 'MINI_SERIES',
          'productionHouseId': '$_houseId',
        });
        expect(r.source, RevenueReportSource.byContentType);
        expect(r.content.single.apiContentType, 'MINI_SERIES');
        expect(r.content.single.groupContentType, 'MINI_SERIES');
        // One type selected: the house's figures for it are the summary.
        expect(r.summary.productionHouseFinal, 1241.9307);
        expect(r.typeSummaries.single.contentType, 'MINI_SERIES');
      });

      test('all types: per-type summaries, no combined total invented',
          () async {
        final b = _Backend((_) => _json(_typeReport([
              _group(content: [
                _row(),
                _row(contentId: 7, title: 'Kissa', category: 'Short Film'),
              ])
            ])));
        final r = await _service(b).fetchByContentType();
        expect(
            b.calls.single.queryParameters.containsKey('contentType'), isFalse);
        expect(
            r.typeSummaries.map((t) => t.contentType), ['MOVIE', 'SHORT_FILM']);
        expect(r.summary.hasAnyValue, isFalse);
        expect(r.content.map((c) => c.key), ['MOVIE|16', 'SHORT_FILM|7']);
      });

      test('another house in any group -> whole report rejected', () async {
        final b = _Backend(
            (_) => _json(_typeReport([_group(), _group(id: _otherHouseId)])));
        await expectLater(
          _service(b).fetchByContentType(),
          throwsA(isA<ProductionHouseRevenueException>()
              .having((e) => e.kind, 'kind', RevenueErrorKind.ownership)),
        );
      });

      test('a foreign row placed directly on a type group is rejected',
          () async {
        final b = _Backend((_) => _json({
              'groups': [
                {
                  'contentType': 'MOVIE',
                  'summary': _summary(),
                  'content': [_row(productionHouseId: _otherHouseId)],
                }
              ]
            }));
        await expectLater(
          _service(b).fetchByContentType(),
          throwsA(isA<ProductionHouseRevenueException>()
              .having((e) => e.kind, 'kind', RevenueErrorKind.ownership)),
        );
      });

      test('groups of a type that was not requested are ignored', () async {
        final b = _Backend((_) => _json(_typeReport([
              _group(content: [
                _row(),
                _row(contentId: 7, title: 'Kissa', category: 'Short Film'),
              ])
            ])));
        final r =
            await _service(b).fetchByContentType(contentType: 'SHORT_FILM');
        expect(r.content.map((c) => c.key), ['SHORT_FILM|7']);
      });

      test('a type-group summary is not shown when ownership is unverifiable',
          () async {
        // No production-house level and rows without house ids: the
        // group's own summary could cover other houses, so it is not used.
        final b = _Backend((_) => _json({
              'groups': [
                {
                  'contentType': 'MOVIE',
                  'summary': _summary(),
                  'content': [_row(productionHouseId: null)],
                }
              ]
            }));
        final r = await _service(b).fetchByContentType(contentType: 'MOVIE');
        expect(r.summary.hasAnyValue, isFalse);
        expect(r.typeSummaries, isEmpty);
      });

      test('several house entries without ids -> unverifiable', () async {
        final b = _Backend((_) => _json({
              'groups': [
                {
                  'contentType': 'MOVIE',
                  'summary': _summary(),
                  'productionHouses': [
                    _group(id: null),
                    _group(id: null),
                  ],
                }
              ]
            }));
        await expectLater(
          _service(b).fetchByContentType(),
          throwsA(isA<ProductionHouseRevenueException>()),
        );
      });
    });

    test('rejects unsupported content types without a request', () async {
      final b = _Backend((_) => _json(_report([_group()])));
      await expectLater(_service(b).fetchReport(contentType: 'PODCAST'),
          throwsA(isA<ProductionHouseRevenueException>()));
      expect(b.calls, isEmpty);
    });
  });

  // ----------------------------------------------------------------- widgets
  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    required bool dark,
    double width = 1440,
  }) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
    await tester.pumpWidget(ChangeNotifierProvider<ThemeProvider>(
      create: (_) => ThemeProvider(isDark: dark),
      child: MaterialApp(theme: theme, home: page),
    ));
    await tester.pumpAndSettle();
  }

  void expectNoPlatformData() {
    for (final t in _platformTexts) {
      expect(find.textContaining(t), findsNothing, reason: t);
    }
    expect(find.textContaining('Promoter'), findsNothing);
  }

  Finder stmt(String id) => find.byKey(Key('revenueStatement:$id'));

  void expectStmt(String id, String text) => expect(
      find.descendant(of: stmt(id), matching: find.text(text)),
      findsOneWidget,
      reason: id);

  Future<void> choose(WidgetTester tester, Key dropdown, String item) async {
    await tester.tap(find.byKey(dropdown));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  final twoTitles = [
    _group(content: [
      _row(),
      _row(
          contentId: 7,
          title: 'Kissa',
          category: 'Short Film',
          extra: {'productionHouseFinal': 999.1234}),
    ])
  ];

  /// API 1 / API 2 from [twoTitles]. by-content/{id} is no longer used, so
  /// it answers 500 to prove it is never called.
  http.Response handler(Uri u) => u.path.contains('/by-content/')
      ? _json({'message': 'by-content must not be called'}, 500)
      : _both(twoTitles)(u);

  Widget page(_Backend b, {int? sessionId = _houseId}) => RevenueManagementPage(
      service: _service(b, sessionId: sessionId), clock: _clock);

  for (final dark in [false, true]) {
    for (final width in [1440.0, 1024.0]) {
      final label = '${dark ? 'dark' : 'light'} @ ${width.toInt()}';

      testWidgets('default: production house revenue statement ($label)',
          (tester) async {
        final b = _Backend(handler);
        await pump(tester, page(b), dark: dark, width: width);
        expect(tester.takeException(), isNull);
        // Production house ID from the session; no content type.
        expect(b.calls, hasLength(1));
        expect(b.reportCalls.single.queryParameters, {
          'fromDate': '2026-11-01',
          'toDate': '2026-11-27',
          'productionHouseId': '123',
        });
        expect(
            find.text('ALL CONTENT CONSOLIDATED - TRANSACTION & REVENUE '
                'SUMMARY (HINDCHITRA FILMS)'),
            findsOneWidget);
        expectStmt('directPurchasesCount', '32');
        expectStmt('giftCount', '(6 orders)'); // summary has no gift units
        expectStmt('totalCustomerRevenue', '2,431.0000');
        expectStmt('line:includedGst18', '370.8305');
        expectStmt('line:productionHouseFinal', '1,241.9307');
        expect(find.text('STEP 1: ₹2,431.0000 PRICE INCLUDES 18% GST'),
            findsOneWidget);
        expect(find.text('STEP 2: PRODUCTION HOUSE (70%) + 10% TDS'),
            findsOneWidget);
        // Content-wise rows of the production house.
        expect(find.byKey(const Key('revenueRow:MOVIE|16')), findsOneWidget);
        expect(
            find.byKey(const Key('revenueRow:SHORT_FILM|7')), findsOneWidget);
        expectNoPlatformData();
      });
    }
  }

  testWidgets('phone width (390) renders without overflow', (tester) async {
    final b = _Backend(handler);
    await pump(tester, page(b), dark: false, width: 390);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('revenueApplyFilters')), findsOneWidget);
    expect(find.byKey(const Key('revenueStatement')), findsOneWidget);
  });

  group('filters', () {
    testWidgets(
        'selecting a content type loads only that type (by-content-type)',
        (tester) async {
      final b = _Backend(handler);
      await pump(tester, page(b), dark: false);
      await choose(
          tester, const Key('revenueContentTypeFilter'), 'Short Film');
      expect(b.reportCalls, hasLength(1));
      expect(b.typeCalls, hasLength(1));
      expect(b.typeCalls.single.queryParameters, {
        'fromDate': '2026-11-01',
        'toDate': '2026-11-27',
        'contentType': 'SHORT_FILM',
        'productionHouseId': '123',
      });
      expect(
          find.text('SHORT FILM CONSOLIDATED - TRANSACTION & REVENUE '
              'SUMMARY (HINDCHITRA FILMS)'),
          findsOneWidget);
      expect(find.byKey(const Key('revenueRow:MOVIE|16')), findsNothing);
      expect(
          find.byKey(const Key('revenueRow:SHORT_FILM|7')), findsOneWidget);

      // The Content filter now offers only Short Film titles.
      await tester.tap(find.byKey(const Key('revenueContentFilter')));
      await tester.pumpAndSettle();
      expect(find.text('Kissa · Short Film'), findsWidgets);
      expect(find.text('Dharau · Movie'), findsNothing);
      await tester.tap(find.text('All content').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'selecting a content shows its row from by-content-type '
        '(by-content is not called)', (tester) async {
      final b = _Backend(handler);
      await pump(tester, page(b), dark: true);
      await choose(
          tester, const Key('revenueContentFilter'), 'Kissa · Short Film');
      expect(b.contentCalls, isEmpty);
      expect(b.calls, hasLength(2));
      expect(b.typeCalls.single.queryParameters, {
        'fromDate': '2026-11-01',
        'toDate': '2026-11-27',
        'contentType': 'SHORT_FILM',
        'productionHouseId': '123',
      });
      expect(
          find.text('KISSA (SHORT FILM) - TRANSACTION & REVENUE SUMMARY'),
          findsOneWidget);
      expectStmt('line:productionHouseFinal', '999.1234');
      // The content table shows only this content.
      expect(find.byKey(const Key('revenueRow:MOVIE|16')), findsNothing);
      expect(
          find.byKey(const Key('revenueRow:SHORT_FILM|7')), findsOneWidget);
      expect(find.textContaining('Kissa (Short Film)'), findsWidgets);
      expect(find.byKey(const Key('revenueBackToAll')), findsOneWidget);
      expectNoPlatformData();
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a content row loads that content; Back returns',
        (tester) async {
      final b = _Backend(handler);
      await pump(tester, page(b), dark: false, width: 1024);
      await tester.ensureVisible(
          find.byKey(const Key('revenueRow:SHORT_FILM|7')));
      await tester.tap(find.byKey(const Key('revenueRow:SHORT_FILM|7')));
      await tester.pumpAndSettle();
      expect(b.contentCalls, isEmpty);
      expect(b.typeCalls.single.queryParameters['contentType'], 'SHORT_FILM');
      expectStmt('line:productionHouseFinal', '999.1234');

      await tester.tap(find.byKey(const Key('revenueBackToAll')));
      await tester.pumpAndSettle();
      expect(b.calls, hasLength(3));
      expect(b.reportCalls, hasLength(2));
      expectStmt('line:productionHouseFinal', '1,241.9307');
      expect(find.byKey(const Key('revenueRow:MOVIE|16')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a content with no revenue in the period shows empty state',
        (tester) async {
      var first = true;
      final b = _Backend((u) {
        if (first) {
          first = false;
          return handler(u);
        }
        return _json(_typeReport([_group(content: [_row()])]));
      });
      await pump(tester, page(b), dark: false);
      await choose(
          tester, const Key('revenueContentFilter'), 'Kissa · Short Film');
      expect(find.byKey(const Key('revenueEmpty')), findsOneWidget);
      expect(find.textContaining('999.1234'), findsNothing);
    });

    testWidgets('Download Excel is enabled only when data is shown',
        (tester) async {
      VoidCallback? onPressed() => tester
          .widget<ButtonStyleButton>(
              find.byKey(const Key('revenueDownloadExcel')))
          .onPressed;
      await pump(tester, page(_Backend(handler)), dark: false);
      expect(onPressed(), isNotNull);
      await pump(
          tester, KeyedSubtree(key: UniqueKey(), child: page(_Backend(_both([])))),
          dark: false);
      expect(onPressed(), isNull);
    });

    testWidgets('a second Apply while loading does not duplicate the call',
        (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final service = ProductionHouseRevenueService(
        get: (url) {
          calls++;
          return calls == 1
              ? Future.value(_json(_report([_group()])))
              : pending.future;
        },
        sessionIdLoader: () async => _houseId,
      );
      await pump(tester,
          RevenueManagementPage(service: service, clock: _clock),
          dark: false);
      await tester.tap(find.byKey(const Key('revenueApplyFilters')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('revenueApplyFilters')),
          warnIfMissed: false);
      await tester.pump();
      expect(calls, 2);
      pending.complete(_json(_report([_group()])));
      await tester.pumpAndSettle();
      expect(calls, 2);
    });

    test('changing the type drops a content of another type', () {
      final c = RevenueReportController(
        service: _service(_Backend(handler)),
        clock: _clock,
      );
      final kissa = PhRevenueContentRow.fromJson(
          _row(contentId: 7, title: 'Kissa', category: 'Short Film'));
      c.setDraft(c.draft.copyWith(content: kissa));
      c.setDraft(c.draft.copyWith(contentType: 'SHORT_FILM'));
      expect(c.draft.content?.key, kissa.key);
      c.setDraft(c.draft.copyWith(contentType: 'MOVIE'));
      expect(c.draft.content, isNull);
      expect(RevenueReportController.viewFor(c.draft), RevenueView.contentType);
      c.dispose();
    });
  });

  group('excel export', () {
    test('workbook holds the statement and content rows as numbers', () {
      final report = PhRevenueRawReport.fromJson(_report([
        _group(content: [
          _row(),
          _row(contentId: 7, title: 'Kissa', category: 'Short Film'),
        ])
      ]));
      final house = report.groups.single;
      final bytes = buildRevenueWorkbook(
        title: 'All Content Consolidated',
        filters: 'Filters: 01 Nov 2026 – 27 Nov 2026',
        summary: house.summary,
        rows: house.content,
        currency: 'INR',
      );
      final book = Excel.decodeBytes(bytes);
      expect(book.tables.keys,
          containsAll(['Revenue Summary', 'Content-wise Revenue']));

      final summary = book.tables['Revenue Summary']!;
      final lines = {
        for (final r in summary.rows.skip(5))
          if (r.isNotEmpty && r[0] != null)
            r[0]!.value.toString(): r[2]?.value.toString()
      };
      double v(String k) => double.parse(lines[k]!);
      expect(v('Total Customer Revenue'), 2431.0);
      expect(v('Production Final'), 1241.9307);
      expect(v('Net Revenue for Sharing'), 2011.5495);
      expect(lines['Direct Purchases Count'], '32');

      final content = book.tables['Content-wise Revenue']!;
      expect(content.rows, hasLength(3)); // header + 2 rows
      expect(content.rows[2][2]!.value.toString(), 'Kissa');
      expect(content.rows[2][3]!.value.toString(), 'Short Film');

      // No platform / promoter / audit data in the file.
      final all = [
        for (final t in book.tables.values)
          for (final r in t.rows)
            for (final c in r) c?.value.toString() ?? ''
      ].join('|');
      for (final t in ['603.4648', '1629.68', 'AUDIT', 'Platform', 'Promoter']) {
        expect(all.contains(t), isFalse, reason: t);
      }
    });

    test('file name reflects scope and dates', () {
      expect(
          revenueExcelFileName(
              scope: 'Short Film',
              from: DateTime(2026, 11, 1),
              to: DateTime(2026, 11, 27)),
          'revenue_short_film_2026-11-01_to_2026-11-27.xlsx');
      expect(revenueExcelFileName(scope: 'All Content'),
          'revenue_all_content_all_time.xlsx');
    });
  });

  group('states', () {
    testWidgets('empty state', (tester) async {
      final b = _Backend(_both([]));
      await pump(tester, page(b), dark: true);
      expect(find.byKey(const Key('revenueEmpty')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('backend error message and retry', (tester) async {
      final b = _Backend((_) => _json({'message': 'Server exploded'}, 500));
      await pump(tester, page(b), dark: false);
      expect(find.byKey(const Key('revenueError')), findsOneWidget);
      expect(find.textContaining('Server exploded'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(b.calls, hasLength(2));
    });

    testWidgets('another house\'s data is not displayed', (tester) async {
      final b = _Backend(_both([_group(), _group(id: _otherHouseId)]));
      await pump(tester, page(b), dark: false);
      expect(find.text(ProductionHouseRevenueService.foreignDataMessage),
          findsOneWidget);
      expect(find.textContaining('1,241.9307'), findsNothing);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('no session -> error and no request', (tester) async {
      final b = _Backend((_) => _json(_report([_group()])));
      await pump(tester, page(b, sessionId: null), dark: true);
      expect(find.text(ProductionHouseRevenueService.noSessionMessage),
          findsOneWidget);
      expect(b.calls, isEmpty);
    });
  });
}
