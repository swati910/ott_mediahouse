import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/constant/api_constant.dart';
import 'package:media_house/app/core/content/content_type.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/app/ui/pages/allContent_page/allContent.dart';
import 'package:media_house/app/ui/pages/released_content_page/released_content.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const tabs = ['Movies', 'Short Films', 'Series', 'All Content'];
  // Initial load (All Content is the default), then each tapped tab.
  const expected = ['ALL', 'movie', 'SHORT_FILM', 'SERIES', 'ALL'];

  test('listing type values: all / movie, other tabs unchanged', () {
    expect(ContentTypeValue.listingQueryValue(ContentTypeValue.all), 'ALL');
    expect(ContentTypeValue.listingQueryValue('MOVIE'), 'movie');
    expect(ContentTypeValue.listingQueryValue('movie'), 'movie'); // paging
    expect(ContentTypeValue.listingQueryValue('ALL'), 'ALL'); // paging
    expect(ContentTypeValue.listingQueryValue(ContentTypeValue.shortFilm),
        'SHORT_FILM');
    expect(ContentTypeValue.listingQueryValue('SERIES'), 'SERIES');
    // The URL builder sends the type it is given, unchanged.
    expect(
        Uri.parse(ApiConstant.filterAdvancedContent(
                mediaHouseId: 3, type: 'ALL', approvalStatus: 'ALL'))
            .queryParameters['type'],
        'ALL');
  });

  /// Pumps [page], then taps each tab label in [tabs] (the last match, so a
  /// page heading with the same text is skipped). Returns, for the initial
  /// load and each tap, the set of `type` values of every
  /// content/filter-advanced request it caused (incl. debounced refreshes
  /// and load-more pages, which must carry the same type).
  Future<List<Set<String?>>> typesSent(
    WidgetTester tester,
    Widget page,
    List<String> tabs, {
    Size size = const Size(1440, 900),
  }) async {
    SharedPreferences.setMockInitialValues({
      'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo'}),
    });
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var current = <String?>{};
    final steps = <Set<String?>>[];
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/api/content/filter-advanced')) {
        current.add(r.url.queryParameters['type']);
      }
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {'content': [], 'totalPages': 0, 'totalElements': 0}
          }),
          200,
          headers: {'content-type': 'application/json'});
    });
    Future<void> settle() async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1)); // debounced refreshes
      await tester.pumpAndSettle();
      steps.add(current);
      current = <String?>{};
    }

    await http.runWithClient(() async {
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => VideoProvider()),
          ChangeNotifierProvider(create: (_) => ShortProvider()),
        ],
        child: MaterialApp(home: Scaffold(body: page)),
      ));
      await settle();
      for (final tab in tabs) {
        await tester.tap(find.text(tab).last);
        await settle();
      }
    }, () => client);
    expect(tester.takeException(), isNull);
    return steps;
  }

  List<Set<String>> expectedSteps() => [
        for (final t in expected) {t}
      ];

  for (final size in const [Size(1440, 900), Size(1024, 768)]) {
    testWidgets(
        'All Content page sends type=ALL / type=movie '
        '(${size.width.toInt()}px)', (tester) async {
      final types =
          await typesSent(tester, const AllContentPage(), tabs, size: size);
      expect(types, expectedSteps());
    });
  }

  testWidgets('Released Content page sends type=ALL / type=movie',
      (tester) async {
    final types = await typesSent(tester, const ReleasedContentPage(), tabs);
    expect(types, expectedSteps());
  });

  testWidgets('Released Content: All Content also lists series',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo'}),
    });
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final client = MockClient((r) async {
      final all = r.url.queryParameters['type'] == 'ALL';
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'contentList': [
                {
                  'id': 1,
                  'title': 'Movie One',
                  'type': 'MOVIE',
                  'approvalStatus': 'APPROVED'
                },
                if (all)
                  {
                    'id': 2,
                    'title': 'Series Two',
                    'type': 'SERIES',
                    'approvalStatus': 'APPROVED'
                  },
              ],
              'totalPages': 1,
              'totalItems': all ? 2 : 1,
              'currentPage': 0,
            }
          }),
          200,
          headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => VideoProvider()),
          ChangeNotifierProvider(create: (_) => ShortProvider()),
        ],
        child: const MaterialApp(home: Scaffold(body: ReleasedContentPage())),
      ));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Content').last);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }, () => client);
    expect(find.textContaining('Movie One'), findsWidgets);
    expect(find.textContaining('Series Two'), findsWidgets);
  });

  test('a reload without a type keeps the tab the list is showing', () async {
    SharedPreferences.setMockInitialValues({});
    final sent = <String?>[];
    final client = MockClient((r) async {
      sent.add(r.url.queryParameters['type']);
      return http.Response(
          jsonEncode({
            'success': true,
            'data': {'contentList': []}
          }),
          200,
          headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      final p = VideoProvider();
      await p.fetchMoviesByStatusAndMediaHouseId('ALL', 3); // page default
      await p.fetchMoviesByStatusAndMediaHouseId('ALL', 3, type: 'SERIES');
      await p.fetchMoviesByStatusAndMediaHouseId('ALL', 3); // reload
      await p.fetchReleasedMoviesByMediaHouseId(3);
    }, () => client);
    expect(sent, ['ALL', 'SERIES', 'SERIES', 'ALL']);
  });
}
