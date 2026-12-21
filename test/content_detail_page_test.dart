import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/constant/prefrense_constant.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/app/ui/pages/movie%20details%20page/MovieDetailsPage.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

const _contentId = 7;

final _content = {
  'id': _contentId,
  'title': 'Test Movie',
  'type': 'MOVIE',
  'approvalStatus': 'approved',
  'mediaHouseId': 5,
  'ratingCount': 2,
  'totalPurchase': 3,
  'views': 40,
};

final _reviews = {
  'success': true,
  'data': {
    'reviewRating': {
      'ratingAvg': 4.5,
      'reviews': [
        {
          'reviewId': 1,
          'contentId': _contentId,
          'userId': 11,
          'rating': 5,
          'title': 'Loved it',
          'comment': 'Great story and acting.',
          'username': 'Asha',
          'userProfile': '',
          'createdAt': DateTime(2025, 2, 1).millisecondsSinceEpoch,
        },
        {
          'reviewId': 2,
          'contentId': _contentId,
          'userId': 12,
          'rating': 4,
          'title': '',
          'comment': '',
          'username': '',
          'userProfile': '',
          'createdAt': DateTime(2025, 1, 1).millisecondsSinceEpoch,
        },
      ],
    },
  },
};

MockClient _client({bool contentFails = false}) => MockClient((r) async {
      final path = r.url.path;
      expect(path, isNot(contains('/admin/')));
      if (path.endsWith('/api/ContentList/getById')) {
        return contentFails
            ? _json({'message': 'down'}, 500)
            : _json({
                'success': true,
                'data': {'ContentList': _content}
              });
      }
      if (path.endsWith('/api/Cast/getByContentId')) {
        return _json({
          'success': true,
          'data': {'cast': []}
        });
      }
      if (path.endsWith('/api/content/$_contentId')) return _json(_reviews);
      if (path.contains('/movie-transactions-by-media-house/5')) {
        return _json({
          'data': [
            {
              'transactionId': 'TXN-REAL-1',
              'movieId': _contentId,
              'customerPayment': 99,
              'status': 'COMPLETED',
            },
          ]
        });
      }
      return _json({'message': 'not found'}, 404);
    });

Future<void> _pump(
  WidgetTester tester, {
  required bool dark,
  required int tab,
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    SharedPreferencesConstant.currentMediaHouse: jsonEncode({'id': 5}),
  });
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => VideoProvider()),
      ChangeNotifierProvider(create: (_) => ThemeProvider(isDark: dark)),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      home: MovieDetailsPage(movieId: _contentId, initialTab: tab),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';
    for (final size in const [Size(1400, 1000), Size(390, 2600)]) {
      final label = size.width > 800 ? 'desktop' : 'mobile';

      testWidgets('reviews tab shows API reviews ($mode, $label)',
          (tester) async {
        await http.runWithClient(() async {
          await _pump(tester, dark: dark, tab: 2, size: size);
          expect(tester.takeException(), isNull);
          expect(find.text('User Reviews & Ratings'), findsOneWidget);
          expect(find.text('4.5 / 5'), findsOneWidget);
          expect(find.text('Asha'), findsOneWidget);
          expect(find.text('Great story and acting.'), findsOneWidget);
          // Missing username/comment are labelled, not invented.
          expect(find.text('User #12'), findsOneWidget);
          expect(find.text('No written comment.'), findsOneWidget);
        }, () => _client());
      });
    }

    testWidgets('transactions tab shows real records ($mode)', (tester) async {
      await http.runWithClient(() async {
        await _pump(tester, dark: dark, tab: 8);
        expect(tester.takeException(), isNull);
        expect(find.text('TXN-REAL-1'), findsOneWidget);
      }, () => _client());
    });
  }

  testWidgets('content load failure shows retry instead of a spinner',
      (tester) async {
    await http.runWithClient(() async {
      await _pump(tester, dark: false, tab: 0);
      expect(find.text('Unable to load content details. Please retry.'),
          findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    }, () => _client(contentFails: true));
  });
}
