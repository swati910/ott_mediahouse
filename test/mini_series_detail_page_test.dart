import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/constant/prefrense_constant.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/mini_series_detail_widgets.dart';
import 'package:media_house/app/ui/pages/shorts/components/short_master_page.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

Map<String, dynamic> _detail({
  List<Map<String, dynamic>>? parts,
  String? approvalStatus = 'APPROVED',
  String description = 'A divine journey of faith and hope.',
  int totalParts = 7,
}) =>
    {
      'id': 1,
      'title': 'Yeshu - A Divine Tale',
      'description': description,
      'poster': 'https://cdn/poster.jpeg',
      'totalParts': totalParts,
      'coinsPerPart': 1.5,
      'creatorName': 'Nitin Sir',
      'viewCount': 1234,
      'likeCount': 56,
      'trending': true,
      'category': 'Inspirational',
      'rentlDuration': 'Seven Days',
      'languageList': [
        {'language': 'English', 'fileUrl': 'https://cdn/audio/en.mp3'},
        {'language': 'Hindi', 'fileUrl': ''},
      ],
      'parts': parts ??
          [
            // Out of order on purpose: the page sorts by part number.
            {
              'partId': '12',
              'partNumber': 2,
              'title': 'The Calling',
              'coins': 5,
              'videoUrl': 'https://cdn/v2.m3u8',
              'thumbnail': 'https://cdn/t2.jpg',
              'durationSec': 3725,
              'views': 2500,
              'likes': 9,
              'freePreview': false,
            },
            {
              'partId': '11',
              'partNumber': 1,
              'title': 'The Beginning',
              'coins': 0,
              'videoUrl': 'https://cdn/v1.m3u8',
              'thumbnail': '',
              'durationSec': 95,
              'views': 10,
              'likes': 2,
              'isFreePreview': true,
            },
            {
              'partId': '13',
              'partNumber': 3,
              'title': 'Untold',
              'coins': 5,
              'videoUrl': '',
              'views': 0,
              'likes': 0,
            },
          ],
      'crewList': ['Meena'],
      if (approvalStatus != null) 'approvalStatus': approvalStatus,
      'uploadDateTime': '2026-11-01T10:00:00',
    };

const _cast = [
  {'castId': 5, 'name': 'Ravi Kumar', 'role': 'Yeshu', 'shortId': 1},
  {'castId': 6, 'name': 'Meena', 'role': 'Director', 'shortId': 1},
];

Future<List<http.Request>> _pump(
  WidgetTester tester, {
  required Map<String, dynamic> detail,
  bool dark = false,
  Size size = const Size(1440, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    SharedPreferencesConstant.currentUser: jsonEncode({'id': 77}),
  });
  final sent = <http.Request>[];
  final client = MockClient((r) async {
    sent.add(r);
    if (r.url.path.endsWith('/api/shortsMaster/1')) {
      return _json({'success': true, 'message': 'ok', 'data': detail});
    }
    if (r.url.path.endsWith('/api/Cast/getByShortId')) {
      return _json({'success': true, 'data': _cast});
    }
    return _json({'message': 'not found'}, 404);
  });
  await http.runWithClient(() async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => ShortProvider(),
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: const ShortMasterPage(shortId: 1),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
  }, () => client);
  return sent;
}

Finder _in(Key key, Finder f) =>
    find.descendant(of: find.byKey(key), matching: f);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('helpers', () {
    test('duration, coins, counts, dates, status', () {
      expect(miniSeriesDuration(95), '01:35');
      expect(miniSeriesDuration(3725), '1:02:05');
      expect(miniSeriesDuration(null), isNull);
      expect(miniSeriesDuration(0), isNull);
      expect(miniSeriesCoins(1.5), '1.5');
      expect(miniSeriesCoins(10), '10');
      expect(miniSeriesCoins(2.0), '2');
      expect(miniSeriesCoins(null), isNull);
      expect(miniSeriesCount(1234567), '1,234,567');
      expect(miniSeriesCount(null), '0');
      expect(miniSeriesDate('2026-11-07T09:00:00'), '07 Nov 2026');
      expect(miniSeriesDate('null'), isNull);
      expect(miniSeriesStatusLabel('PENDING_REVIEW'), 'Pending Review');
      expect(miniSeriesStatusLabel(null), isNull);
    });
  });

  for (final dark in [false, true]) {
    for (final size in const [
      Size(1440, 900),
      Size(1024, 768),
      Size(400, 820),
    ]) {
      final label =
          '${dark ? 'dark' : 'light'} ${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('shows header, stats, cast and episodes ($label)',
          (tester) async {
        final sent =
            await _pump(tester, detail: _detail(), dark: dark, size: size);
        expect(tester.takeException(), isNull, reason: 'no overflow');

        // Detail loaded for the signed-in user.
        final detailCall =
            sent.firstWhere((r) => r.url.path.endsWith('/shortsMaster/1'));
        expect(detailCall.url.queryParameters['userId'], '77');

        // A. Header
        const hero = Key('miniSeriesHero');
        expect(_in(hero, find.text('Yeshu - A Divine Tale')), findsWidgets);
        expect(_in(hero, find.text('Inspirational')), findsOneWidget);
        expect(_in(hero, find.text('Approved')), findsOneWidget);
        expect(_in(hero, find.text('Trending')), findsOneWidget);
        expect(_in(hero, find.text('7 Episodes')), findsOneWidget);
        expect(_in(hero, find.text('1.5 / ep')), findsOneWidget);
        expect(_in(hero, find.text('Rental: Seven Days')), findsOneWidget);
        expect(_in(hero, find.text('English, Hindi')), findsOneWidget);
        expect(_in(hero, find.text('1,234 views')), findsOneWidget);
        expect(_in(hero, find.text('56 likes')), findsOneWidget);
        expect(find.byKey(const Key('miniSeriesEdit')), findsOneWidget);
        expect(find.byKey(const Key('miniSeriesDelete')), findsOneWidget);

        // B. Description + information (preserved on Overview)
        const about = Key('miniSeriesAbout');
        expect(_in(about, find.text('A divine journey of faith and hope.')),
            findsOneWidget);
        expect(_in(about, find.text('Nitin Sir')), findsOneWidget);
        expect(_in(about, find.text('Seven Days')), findsOneWidget);
        expect(_in(about, find.text('01 Nov 2026')), findsOneWidget);
        expect(_in(about, find.text('APPROVED ON')), findsNothing);

        // C. Cast & Crew (preserved on Overview)
        expect(_in(const Key('miniSeriesCast'), find.text('Ravi Kumar')),
            findsOneWidget);
        expect(_in(const Key('miniSeriesCrew'), find.text('Director')),
            findsOneWidget);

        // D. Switch to Episodes tab to verify episodes, sorted by part number
        await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Episodes')));
        await tester.tap(find.byKey(const Key('miniSeriesTab-Episodes')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('3 of 7 added'), findsOneWidget);
        const ep1 = Key('miniSeriesEpisode-11');
        const ep2 = Key('miniSeriesEpisode-12');
        const ep3 = Key('miniSeriesEpisode-13');
        expect(_in(ep1, find.textContaining('The Beginning')), findsOneWidget);
        expect(_in(ep1, find.text('01:35')), findsOneWidget);
        expect(_in(ep1, find.text('FREE')), findsOneWidget);
        expect(_in(ep1, find.textContaining('coin')), findsNothing);
        expect(_in(ep2, find.text('1:02:05')), findsOneWidget);
        expect(_in(ep2, find.text('5 coins')), findsOneWidget);
        expect(_in(ep2, find.text('2,500')), findsOneWidget);
        expect(_in(ep2, find.text('FREE')), findsNothing);
        expect(_in(ep3, find.text('No video')), findsOneWidget);
        expect(
            tester.getTopLeft(find.byKey(ep1)).dy <=
                tester.getTopLeft(find.byKey(ep3)).dy,
            isTrue,
            reason: 'Part 1 is shown before Part 3');

        // Preview enabled only for episodes with a video.
        final play3 = tester.widget<TextButton>(find.descendant(
            of: find.byKey(ep3), matching: find.byType(TextButton)));
        expect(play3.onPressed, isNull);
        final play2 = tester.widget<TextButton>(find.descendant(
            of: find.byKey(ep2), matching: find.byType(TextButton)));
        expect(play2.onPressed, isNotNull);

        // Add Parts available while parts are missing.
        final add = tester.widget<ButtonStyleButton>(
            find.byKey(const Key('miniSeriesAddParts')));
        expect(add.onPressed, isNotNull);

        expect(find.textContaining('null'), findsNothing);
      });
    }
  }

  for (final size in const [Size(1440, 900), Size(400, 820)]) {
    testWidgets(
        'empty episodes state, no approval status invented (${size.width.toInt()})',
        (tester) async {
      await _pump(tester,
          detail: _detail(parts: const [], approvalStatus: null), size: size);
      await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Episodes')));
      await tester.tap(find.byKey(const Key('miniSeriesTab-Episodes')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('miniSeriesEpisodesEmpty')), findsOneWidget);
      expect(find.text('No episodes added yet'), findsOneWidget);
      expect(find.text('0 of 7 added'), findsOneWidget);
      expect(find.text('Approval Status'), findsNothing);
      expect(find.text('Approved'), findsNothing);
      expect(find.textContaining('null'), findsNothing);
    });
  }

  testWidgets('all parts added disables Add Parts; long text collapses',
      (tester) async {
    await _pump(
      tester,
      dark: true,
      size: const Size(1024, 768),
      detail: _detail(
        totalParts: 1,
        description: 'Long story. ' * 60,
        parts: const [
          {
            'partId': '11',
            'partNumber': 1,
            'title': 'Only',
            'description': 'First part summary.',
            'videoUrl': 'https://cdn/v1.m3u8',
          }
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Show more'));
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('miniSeriesTab-Episodes')));
    await tester.tap(find.byKey(const Key('miniSeriesTab-Episodes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('All Parts Added'), findsOneWidget);
    final add = tester
        .widget<ButtonStyleButton>(find.byKey(const Key('miniSeriesAddParts')));
    expect(add.onPressed, isNull);
  });

  testWidgets('a missing session shows the sign-in message', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => ShortProvider(),
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ShortMasterPage(shortId: 1),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('session could not be read'), findsOneWidget);
  });
}
