import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/mini_series_cast_crew_section.dart';
import 'package:media_house/data/models/response/short_detail_response.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

const _records = [
  {
    'castId': 5,
    'name': 'Ravi Kumar',
    'role': 'Yeshu',
    'image': 'https://cdn/ravi.jpg',
    'description': 'Lead',
    'shortId': 1
  },
  {'castId': 7, 'name': 'Asha', 'role': '', 'image': '', 'shortId': 1},
  {'castId': 6, 'name': 'Meena', 'role': 'Director', 'image': '', 'shortId': 1},
  // Same member saved twice by an older retry.
  {'castId': 8, 'name': 'ravi kumar', 'role': 'YESHU', 'image': '', 'shortId': 1},
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('mapping', () {
    test('records split by the series crewList, de-duplicated', () {
      final r = ShortProvider.castCrewForDisplay(
        records: [for (final m in _records) Map<String, dynamic>.from(m)],
        crewNames: ['Meena'],
      );
      expect(r.cast.map((m) => m['name']), ['Ravi Kumar', 'Asha']);
      expect(r.cast.first['image'], 'https://cdn/ravi.jpg');
      expect(r.cast.first['role'], 'Yeshu');
      expect(r.crew.map((m) => m['name']), ['Meena']);
      expect(r.crew.single['role'], 'Director');
    });

    test('names saved only on the series are shown, never twice', () {
      final r = ShortProvider.castCrewForDisplay(
        records: [
          {'castId': 6, 'name': 'Meena', 'role': 'Director'}
        ],
        castNames: ['Ravi', 'Meena'],
        crewNames: ['Meena', 'Karan'],
      );
      expect(r.cast.map((m) => m['name']), ['Ravi']);
      expect(r.crew.map((m) => m['name']), ['Meena', 'Karan']);
    });

    test('nothing saved: both lists empty; API down: names only', () {
      final none = ShortProvider.castCrewForDisplay(records: const []);
      expect(none.cast, isEmpty);
      expect(none.crew, isEmpty);
      final down = ShortProvider.castCrewForDisplay(
          records: null, crewNames: ['Meena']);
      expect(down.crew.single, containsPair('name', 'Meena'));
    });

    test('the detail model reads castList when the API returns it', () {
      final m = ShortDetailModel.fromJson({
        'id': 1,
        'castList': ['Ravi', '', null],
        'crewList': ['Meena'],
      });
      expect(m.castList, ['Ravi']);
      expect(ShortDetailModel.fromJson({'id': 1}).castList, isNull);
    });
  });

  group('section', () {
    Future<List<http.Request>> pump(
      WidgetTester tester, {
      required ShortDetailModel detail,
      required http.Response Function(http.Request) respond,
      bool dark = false,
      Size size = const Size(1200, 900),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final sent = <http.Request>[];
      final client = MockClient((r) async {
        sent.add(r);
        return respond(r);
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(ChangeNotifierProvider(
          create: (_) => ShortProvider(),
          child: MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MiniSeriesCastCrewSection(detail: detail),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
      }, () => client);
      return sent;
    }

    for (final dark in [false, true]) {
      testWidgets(
          'shows Cast and Crew of this series (${dark ? 'dark' : 'light'})',
          (tester) async {
        final sent = await pump(
          tester,
          dark: dark,
          detail: ShortDetailModel.fromJson({
            'id': 42,
            'crewList': ['Meena'],
          }),
          respond: (_) => _json({'success': true, 'data': _records}),
        );
        // Only this series' cast, through the existing cast API.
        expect(sent.single.url.path, '/ott/api/Cast/getByShortId');
        expect(sent.single.url.queryParameters['shortId'], '42');

        final cast = find.byKey(const Key('miniSeriesCast'));
        final crew = find.byKey(const Key('miniSeriesCrew'));
        expect(find.descendant(of: cast, matching: find.text('Cast (2)')),
            findsOneWidget);
        expect(find.descendant(of: cast, matching: find.text('Ravi Kumar')),
            findsOneWidget);
        expect(find.descendant(of: cast, matching: find.text('Yeshu')),
            findsOneWidget);
        expect(find.descendant(of: crew, matching: find.text('Meena')),
            findsOneWidget);
        expect(find.descendant(of: crew, matching: find.text('Director')),
            findsOneWidget);
        // Missing image -> initials; missing role -> no "null" text.
        expect(find.text('A'), findsOneWidget); // Asha
        expect(find.textContaining('null'), findsNothing);

        // Text is drawn in the theme's foreground colour.
        final name = tester.widget<Text>(find.text('Ravi Kumar'));
        expect(name.style!.color,
            dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('empty states for a series without cast or crew',
        (tester) async {
      await pump(
        tester,
        detail: ShortDetailModel.fromJson({'id': 7}),
        respond: (_) => _json({'success': false, 'message': 'No cast'}, 404),
      );
      expect(find.text('No cast members added.'), findsOneWidget);
      expect(find.text('No crew members added.'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a failed load says so and offers Retry, page still shown',
        (tester) async {
      await pump(
        tester,
        detail: ShortDetailModel.fromJson({
          'id': 7,
          'crewList': ['Meena']
        }),
        respond: (_) => _json({'message': 'boom'}, 500),
      );
      expect(find.textContaining('showing saved names only'), findsOneWidget);
      expect(find.text('Meena'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('a reloaded detail (after Edit) fetches the latest members',
        (tester) async {
      var version = 0;
      final sent = <http.Request>[];
      final client = MockClient((r) async {
        sent.add(r);
        return _json({
          'success': true,
          'data': version == 0
              ? [_records.first]
              : [
                  _records.first,
                  {'castId': 9, 'name': 'Priya', 'role': 'Mary', 'shortId': 1}
                ]
        });
      });
      final detail = ValueNotifier(ShortDetailModel.fromJson({'id': 1}));
      await http.runWithClient(() async {
        await tester.pumpWidget(ChangeNotifierProvider(
          create: (_) => ShortProvider(),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: ValueListenableBuilder<ShortDetailModel>(
                valueListenable: detail,
                builder: (_, d, __) => MiniSeriesCastCrewSection(detail: d),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Priya'), findsNothing);
        version = 1;
        detail.value = ShortDetailModel.fromJson({'id': 1}); // page refetch
        await tester.pumpAndSettle();
      }, () => client);
      expect(sent, hasLength(2));
      expect(find.text('Priya'), findsOneWidget);
    });

    testWidgets('fits a tablet width without overflow', (tester) async {
      await pump(
        tester,
        size: const Size(800, 1100),
        detail: ShortDetailModel.fromJson({
          'id': 1,
          'crewList': ['Meena']
        }),
        respond: (_) => _json({
          'success': true,
          'data': [
            for (var i = 0; i < 14; i++)
              {'castId': 100 + i, 'name': 'Member number $i', 'role': 'Role $i'}
          ]
        }),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Cast (14)'), findsOneWidget);
    });
  });
}
