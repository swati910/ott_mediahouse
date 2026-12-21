import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/constant/prefrense_constant.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/edit_short_part.dart';
import 'package:media_house/app/ui/pages/shorts/components/short_master_page.dart';
import 'package:media_house/data/models/json_numbers.dart';
import 'package:media_house/data/models/response/short_detail_response.dart';
import 'package:media_house/data/models/shorts.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regression: a part priced at 0.1 coins made the detail page fail with
/// "TypeError: 0.1: type 'double' is not a subtype of type 'int?'"
/// (`ShortPartModel.coins` was `int?`).
Map<String, dynamic> _detail(List<Map<String, dynamic>> parts,
        {Object? coinsPerPart = 0.1}) =>
    {
      'id': 1,
      'title': 'Decimal Series',
      'description': 'Prices with decimals',
      'poster': '',
      'totalParts': 3,
      'coinsPerPart': coinsPerPart,
      'creatorName': 'Creator',
      'viewCount': 12.0, // integer count sent as a double
      'likeCount': 3,
      'category': 'Drama',
      'rentlDuration': 'Seven Days',
      'parts': parts,
      'approvalStatus': 'APPROVED',
    };

Map<String, dynamic> _part(String id, int number, Object? coins) => {
      'partId': id,
      'partNumber': number,
      'title': 'Episode $number',
      'coins': coins,
      'videoUrl': 'https://cdn/v$number.m3u8',
      'durationSec': 95,
      'views': 4,
      'likes': 1,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('jsonNum / jsonInt', () {
    test('decimal values are kept exactly; whole numbers stay int', () {
      for (final v in [0, 0.1, 0.01, 1, 1.5, 10.50, 99.99, 100.00]) {
        expect(jsonNum(v), v, reason: '$v');
      }
      expect(jsonNum(0.1), isA<double>());
      expect(jsonNum(5), isA<int>());
      expect(jsonNum('0.1'), 0.1);
      expect(jsonNum('5'), 5);
      expect(jsonNum('5'), isA<int>());
      expect(jsonNum(null), isNull);
      expect(jsonNum(''), isNull);
      expect(jsonNum('abc'), isNull);
      expect(jsonInt(12.0), 12);
      expect(jsonInt('7'), 7);
      expect(jsonInt(null), isNull);
    });
  });

  group('models', () {
    test('ShortPartModel.coins accepts int, decimal, string and null', () {
      final detail = ShortDetailResponse.fromJson({
        'success': true,
        'data': _detail([
          _part('1', 1, 0.1),
          _part('2', 2, 5),
          _part('3', 3, '2.5'),
          _part('4', 4, null),
          _part('5', 5, 10.50),
        ]),
      }).data!;
      final coins = detail.parts!.map((p) => p.coins).toList();
      expect(coins, [0.1, 5, 2.5, null, 10.5]);
      expect(detail.parts!.first.coins, isA<double>());
      expect(detail.parts![1].coins, isA<int>());
      expect(detail.coinsPerPart, 0.1);
      expect(detail.viewCount, 12);
      // Sent back unchanged (no rounding).
      expect(detail.parts!.first.toJson()['coins'], 0.1);
      expect(detail.toJson()['coinsPerPart'], 0.1);
    });

    test('mini series list model accepts decimal coinsPerPart', () {
      final list = ShortMasterResponse.fromJson({
        'success': true,
        'data': {
          'totalItems': 2.0,
          'miniSeries': [
            {'id': 1, 'title': 'A', 'coinsPerPart': 0.1},
            {'id': 2, 'title': 'B', 'coinsPerPart': '99.99'},
          ],
        },
      });
      expect(list.data!.miniSeries!.map((s) => s.coinsPerPart), [0.1, 99.99]);
      expect(list.data!.totalItems, 2);
    });
  });

  group('Edit episode', () {
    test('accepts decimal prices and keeps them exactly when saving', () {
      for (final ok in ['0', '0.1', '0.01', '1', '1.5', '10.50', '99.99']) {
        expect(
            EditShortPartDialog.validate(
              title: 'T',
              partNumber: '1',
              coins: ok,
              videoUrl: 'v',
              otherPartNumbers: const [],
              totalParts: 3,
            ),
            isNull,
            reason: ok);
      }
      for (final bad in ['', '-1', 'abc']) {
        expect(
            EditShortPartDialog.validate(
              title: 'T',
              partNumber: '1',
              coins: bad,
              videoUrl: 'v',
              otherPartNumbers: const [],
              totalParts: 3,
            ),
            'Please enter a valid coin price.',
            reason: bad);
      }

      final original = ShortPartModel.fromJson(_part('11', 1, 0.1));
      Map<String, dynamic> body(num coins) => EditShortPartDialog.buildUpdateBody(
            original: original,
            shortId: 1,
            fullRecordLoaded: true,
            title: 'T',
            description: '',
            partNumber: 1,
            coins: coins,
            videoUrl: 'v',
            thumbnail: null,
            audioFileUrl: null,
            subtitleFileUrl: null,
            newDurationSec: null,
            isFreePreview: false,
          );
      expect(body(0.1)['coins'], 0.1);
      expect(body(5)['coins'], 5);
      expect(body(5)['coins'], isA<int>()); // integers serialised as before
      expect(jsonEncode({'coins': body(0.1)['coins']}), '{"coins":0.1}');
    });
  });

  testWidgets('detail page opens with a 0.1-coin part and shows all parts',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      SharedPreferencesConstant.currentUser: jsonEncode({'id': 77}),
    });
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/api/shortsMaster/1')) {
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'success': true,
              'data': _detail([
                _part('11', 1, 0.1),
                _part('12', 2, 1),
                _part('13', 3, 10.5),
              ]),
            })),
            200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'success': true, 'data': []}), 200,
          headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => ShortProvider(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ShortMasterPage(shortId: 1),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
    }, () => client);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('TypeError'), findsNothing);
    expect(find.textContaining('subtype'), findsNothing);
    expect(find.text('Decimal Series'), findsWidgets);
    for (final n in [1, 2, 3]) {
      expect(find.text('Episode $n'), findsWidgets, reason: 'Episode $n');
    }
    expect(find.text('0.1 coins'), findsOneWidget);
    expect(find.text('1 coin'), findsOneWidget);
    expect(find.text('10.5 coins'), findsOneWidget);
    // Series price shown exactly (no rounding to 0).
    expect(find.textContaining('0.1'), findsWidgets);
  });
}
