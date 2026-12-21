import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/navigation/app_navigator.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/add_short_master.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('request body is exactly the existing Add Short Master contract', () {
    final body = AddShortMaster.buildRequestBody(
      title: ' Yeshu – A Divine Tale ',
      description: 'Mini Series description',
      category: 'Inspirational',
      creatorName: 'Nitin Sir',
      posterUrl: 'https://cdn/poster.jpeg',
      languages: ['English'],
      totalParts: 7,
      coinsPerPart: 1,
      rentalDuration: 'Seven Days',
      isTrending: false,
      crew: [
        {'name': 'Meena', 'role': 'Director'},
        {'name': '  ', 'role': 'X'},
      ],
      mediaHouseId: 3,
      now: DateTime.utc(2026, 11, 17, 10, 0, 29, 615),
    );
    expect(body, {
      'approvalStatus': 'PENDING',
      'approvedDateTime': '2026-11-17T10:00:29.615Z',
      'category': 'Inspirational',
      'coinsPerPart': 1,
      'creatorName': 'Nitin Sir',
      'crewList': ['Meena'],
      'description': 'Mini Series description',
      'isTrending': false,
      'languageList': [
        {'fileUrl': '', 'language': 'English'}
      ],
      'likeCount': 0,
      'mediaHouseId': 3,
      'posterUrl': 'https://cdn/poster.jpeg',
      'rentlDuration': 'Seven Days',
      'title': 'Yeshu – A Divine Tale',
      'totalParts': 7,
      'uploadDateTime': '2026-11-17T10:00:29.615Z',
      'viewCount': 0,
    });
    // Types the API expects.
    expect(body['totalParts'], isA<int>());
    expect(body['coinsPerPart'], isA<int>());
    expect(body['crewList'], isA<List<String>>());
  });

  group('form', () {
    Future<void> pumpForm(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => ShortProvider(),
        child: MaterialApp(
          scaffoldMessengerKey: globalMessengerKey,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => AddShortMaster.show(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> tapNext(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('miniSeriesNext')));
      await tester.pumpAndSettle();
    }

    const hints = {
      'Mini Series Title': 'Enter mini series title',
      'Description': 'Enter a short description (at least 10 characters)',
      'Creator Name': 'Enter creator name',
      'Custom Category': 'Enter category (e.g. Inspirational)',
    };

    Future<void> enter(WidgetTester tester, String label, String text) async {
      await tester.enterText(
          find.widgetWithText(TextFormField, hints[label]!), text);
      await tester.pump();
    }

    testWidgets('languages come first, then files, then the details',
        (tester) async {
      await pumpForm(tester);
      expect(find.text('Upload Mini Series'), findsOneWidget);
      expect(find.text('Step 1/6'), findsOneWidget);
      expect(find.text('Select Languages'), findsWidgets);
      expect(find.text('Cancel'), findsOneWidget);

      // Step 1: a language is required before moving on.
      await tapNext(tester);
      expect(find.text('Select at least one language'), findsOneWidget);
      expect(find.text('Step 1/6'), findsOneWidget);

      await tester.tap(find.byKey(const Key('miniSeriesLanguages')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, 'Other language'), 'English, Hindi');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('English'), findsOneWidget); // chip
      expect(find.text('Hindi'), findsOneWidget);

      // Step 2: one file row per selected language.
      await tapNext(tester);
      expect(find.text('Step 2/6'), findsOneWidget);
      expect(find.byKey(const Key('miniSeriesLanguageFile:English')),
          findsOneWidget);
      expect(find.byKey(const Key('miniSeriesLanguageFile:Hindi')),
          findsOneWidget);
      expect(find.text('No audio file'), findsNWidgets(2));

      // Step 3: basic information + poster.
      await tapNext(tester);
      expect(find.text('Step 3/6'), findsOneWidget);
      expect(find.text('Upload Poster'), findsOneWidget);
      await tapNext(tester);
      expect(find.text('Title must be at least 3 characters'), findsOneWidget);

      await enter(tester, 'Mini Series Title', 'Yeshu – A Divine Tale');
      await enter(tester, 'Description', 'A long enough description.');
      await enter(tester, 'Creator Name', 'Nitin Sir');
      await tapNext(tester);
      expect(find.text('Please select a category'), findsOneWidget);

      // Category dropdown with "Other" -> custom category field.
      await tester.tap(find.byKey(const Key('miniSeriesDropdown:Category')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Other').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Custom Category', findRichText: true),
          findsOneWidget);
      await enter(tester, 'Custom Category', 'Inspirational');

      // The poster is still required.
      await tapNext(tester);
      expect(find.text('Poster image is required'), findsOneWidget);
      expect(find.text('Step 3/6'), findsOneWidget);

      // Previous goes back with everything kept.
      await tester.tap(find.byKey(const Key('miniSeriesBack')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('miniSeriesBack')));
      await tester.pumpAndSettle();
      expect(find.text('Step 1/6'), findsOneWidget);
      expect(find.text('English, Hindi'), findsOneWidget);
      await tapNext(tester);
      await tapNext(tester);
      expect(find.text('Yeshu – A Divine Tale'), findsOneWidget);
    });

    test('an uploaded language file goes in that language\'s fileUrl', () {
      final body = AddShortMaster.buildRequestBody(
        title: 'T',
        description: 'Description',
        category: 'Drama',
        creatorName: 'C',
        posterUrl: 'p',
        languages: ['English', 'Hindi'],
        languageFiles: {'Hindi': 'https://cdn/hi.mp3'},
        totalParts: 2,
        coinsPerPart: 1,
        rentalDuration: 'One Day',
        isTrending: false,
        crew: const [],
        mediaHouseId: 3,
        now: DateTime.utc(2026),
      );
      expect(body['languageList'], [
        {'fileUrl': '', 'language': 'English'},
        {'fileUrl': 'https://cdn/hi.mp3', 'language': 'Hindi'},
      ]);
    });

    testWidgets('Cancel asks before discarding entered details',
        (tester) async {
      await pumpForm(tester);
      // Step 1 is now Languages: picking one is unsaved input.
      await tester.tap(find.byKey(const Key('miniSeriesLanguages')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, 'Other language'), 'English');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('miniSeriesBack'))); // Cancel
      await tester.pumpAndSettle();
      expect(find.text('Discard Mini Series?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Upload Mini Series'), findsOneWidget);

      await tester.tap(find.byKey(const Key('miniSeriesBack')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Upload Mini Series'), findsNothing);
    });

    testWidgets('an untouched form closes without asking', (tester) async {
      await pumpForm(tester);
      await tester.tap(find.byKey(const Key('miniSeriesBack')));
      await tester.pumpAndSettle();
      expect(find.text('Discard Mini Series?'), findsNothing);
      expect(find.text('Upload Mini Series'), findsNothing);
    });
  });

  group('layout', () {
    for (final size in const [
      Size(1440, 900), // desktop
      Size(1024, 768), // tablet landscape
      Size(800, 1100), // tablet portrait
      Size(400, 820), // phone
    ]) {
      for (var step = 0; step < 6; step++) {
        testWidgets('step ${step + 1} renders without overflow at '
            '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(ChangeNotifierProvider(
            create: (_) => ShortProvider(),
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Dialog(
                    child: SizedBox(
                      width: size.width < 600 ? size.width * 0.8 : (size.width * 0.5).clamp(560.0, 900.0),
                      child: AddMiniSeriesForm(initialPage: step),
                    ),
                  ),
                ),
              ),
            ),
          ));
          await tester.pumpAndSettle();
          expect(find.text('Step ${step + 1}/6'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
