import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/core/navigation/app_navigator.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/app/ui/pages/shorts/components/add_short_master.dart';
import 'package:media_house/app/ui/pages/shorts/components/edit_short_master_page.dart';
import 'package:media_house/app/ui/pages/shorts/components/edit_short_part.dart';
import 'package:media_house/data/models/response/short_detail_response.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A saved series as GET /api/shortsMaster/{id} returns it.
Map<String, dynamic> _seriesJson() => {
      'id': 1,
      'title': 'Yeshu – A Divine Tale',
      'description': 'A divine journey of faith and hope.',
      'poster': 'https://cdn/poster.jpeg',
      'totalParts': 7,
      'coinsPerPart': 1,
      'creatorName': 'Nitin Sir',
      'viewCount': 12,
      'likeCount': 3,
      'trending': true,
      'category': 'Inspirational',
      'rentlDuration': 'Seven Days',
      'languageList': [
        {'language': 'English', 'fileUrl': 'https://cdn/audio/en.mp3'},
        {'language': 'Hindi', 'fileUrl': ''},
      ],
      'parts': [
        {'partId': '11', 'partNumber': 1, 'title': 'Episode 1'},
        {'partId': '12', 'partNumber': 2, 'title': 'Episode 2'},
      ],
      'crewList': ['Meena'],
      'approvalStatus': 'APPROVED',
      'approvedDateTime': '2026-11-07T09:00:00Z',
      'uploadDateTime': '2026-11-06T10:00:00Z',
      'mediaHouseId': 3,
    };

const _castRecords = [
  {
    'castId': 5,
    'name': 'Ravi',
    'role': 'Yeshu',
    'image': '',
    'description': 'Lead',
    'shortId': 1
  },
  {'castId': 6, 'name': 'Meena', 'role': 'Director', 'image': '', 'shortId': 1},
];

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json'});

/// Records every request and answers like the backend.
class _Backend {
  final requests = <http.Request>[];
  http.Response Function(http.Request)? masterPut;
  http.Response Function(http.Request)? partPut;
  Map<String, dynamic>? partRecord;

  late final client = MockClient((req) async {
    requests.add(req);
    final path = req.url.path;
    if (req.method == 'GET' && path.endsWith('/api/Cast/getByShortId')) {
      return _json({'success': true, 'data': _castRecords});
    }
    if (req.method == 'PUT' && path.contains('/api/shortsMaster/')) {
      return masterPut?.call(req) ??
          _json({'success': true, 'message': 'Short updated successfully'});
    }
    if (req.method == 'GET' && path.contains('/api/short-parts/')) {
      return partRecord == null
          ? _json({'success': false, 'message': 'Not found'}, 404)
          : _json({'success': true, 'data': partRecord});
    }
    if (req.method == 'PUT' && path.contains('/api/short-parts/')) {
      return partPut?.call(req) ??
          _json({'success': true, 'message': 'Short part updated'});
    }
    if (path.endsWith('/api/Cast/Update') ||
        path.endsWith('/api/saveCast') ||
        path.contains('/api/deleteCastBy/')) {
      return _json({'success': true, 'message': 'ok'});
    }
    return _json({'success': false, 'message': 'unexpected'}, 500);
  });

  List<http.Request> where(String method, String pathPart) => requests
      .where((r) => r.method == method && r.url.path.contains(pathPart))
      .toList();

  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
}

Future<void> _pump(WidgetTester tester, Widget dialog,
    {Size size = const Size(1400, 1100)}) async {
  tester.view.physicalSize = size;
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
              onPressed: () => showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => Dialog(
                  backgroundColor: Colors.transparent,
                  insetPadding: const EdgeInsets.all(24),
                  child: dialog,
                ),
              ),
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

Future<void> _enter(WidgetTester tester, String hint, String text) async {
  await tester.enterText(find.widgetWithText(TextFormField, hint), text);
  await tester.pump();
}

/// Edit-form steps: 0 Languages, 1 Language files, 2 Basic info,
/// 3 Configuration, 4 Cast & Crew, 5 Review.
Future<void> _forward(WidgetTester tester, int steps) async {
  for (var i = 0; i < steps; i++) {
    await tester.tap(find.byKey(const Key('miniSeriesStepNext')));
    await tester.pumpAndSettle();
  }
}

Future<void> _back(WidgetTester tester, int steps) async {
  for (var i = 0; i < steps; i++) {
    await tester.tap(find.byKey(const Key('miniSeriesBack')));
    await tester.pumpAndSettle();
  }
}

String _fieldText(WidgetTester tester, String hint) => tester
    .widget<TextFormField>(find.widgetWithText(TextFormField, hint))
    .controller!
    .text;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('model', () {
    test('optional master fields are parsed, missing ones stay null', () {
      final m = ShortDetailModel.fromJson(_seriesJson());
      expect(m.crewList, ['Meena']);
      expect(m.approvalStatus, 'APPROVED');
      expect(m.mediaHouseId, 3);
      expect(m.trendingFlag, isTrue); // API key "trending"

      final bare = ShortDetailModel.fromJson({'id': 2, 'title': 'x'});
      expect(bare.crewList, isNull);
      expect(bare.approvalStatus, isNull);
      expect(bare.trendingFlag, isFalse);
    });

    test('the full part record (id, description, audio, subtitle) parses', () {
      final p = ShortPartModel.fromJson({
        'id': 11,
        'shortId': 1,
        'description': 'd',
        'audioFileUrl': 'https://cdn/a.mp3',
        'subtitleFileUrl': 'https://cdn/s.vtt',
        'freePreview': true,
      });
      expect(p.partId, '11');
      expect(p.shortId, 1);
      expect(p.description, 'd');
      expect(p.audioFileUrl, 'https://cdn/a.mp3');
      expect(p.subtitleFileUrl, 'https://cdn/s.vtt');
      expect(p.freePreviewFlag, isTrue);
    });
  });

  group('Update Short Master body', () {
    Map<String, dynamic> build(ShortDetailModel existing) =>
        AddShortMaster.buildUpdateRequestBody(
          existing: existing,
          title: ' New title ',
          description: 'A divine journey of faith and hope.',
          category: 'Inspirational',
          creatorName: 'Nitin Sir',
          posterUrl: 'https://cdn/poster.jpeg',
          languages: ['English', 'Hindi'],
          languageFiles: {'English': 'https://cdn/audio/en.mp3'},
          totalParts: 7,
          coinsPerPart: 2,
          rentalDuration: 'Seven Days',
          isTrending: true,
          crew: [
            {'name': 'Meena', 'role': 'Director'}
          ],
          mediaHouseId: 99,
        );

    test('keeps system fields and language files as loaded', () {
      final body = build(ShortDetailModel.fromJson(_seriesJson()));
      expect(body, {
        'title': 'New title',
        'description': 'A divine journey of faith and hope.',
        'category': 'Inspirational',
        'creatorName': 'Nitin Sir',
        'posterUrl': 'https://cdn/poster.jpeg',
        'languageList': [
          {'fileUrl': 'https://cdn/audio/en.mp3', 'language': 'English'},
          {'fileUrl': '', 'language': 'Hindi'},
        ],
        'totalParts': 7,
        'coinsPerPart': 2,
        'rentlDuration': 'Seven Days',
        'isTrending': true,
        'crewList': ['Meena'],
        'likeCount': 3,
        'viewCount': 12,
        'mediaHouseId': 3, // the series' own, not the session's
        'approvalStatus': 'APPROVED',
        'approvedDateTime': '2026-11-07T09:00:00Z',
        'uploadDateTime': '2026-11-06T10:00:00Z',
      });
      // Every key is a ShortMasterRequestDto field (plus the id sent before).
      const dto = {
        'id',
        'approvalStatus',
        'approvedDateTime',
        'category',
        'coinsPerPart',
        'creatorName',
        'crewList',
        'description',
        'isTrending',
        'languageList',
        'likeCount',
        'mediaHouseId',
        'posterUrl',
        'rentlDuration',
        'title',
        'totalParts',
        'uploadDateTime',
        'viewCount',
      };
      expect(dto.containsAll(body.keys), isTrue);
    });

    test('system fields the API did not return are left out, not defaulted',
        () {
      final body = build(ShortDetailModel.fromJson({'id': 1}));
      for (final key in [
        'approvalStatus',
        'approvedDateTime',
        'uploadDateTime',
        'likeCount',
        'viewCount'
      ]) {
        expect(body.containsKey(key), isFalse, reason: key);
      }
      expect(body['mediaHouseId'], 99);
    });

    test('an unknown crewList is not overwritten with an empty list', () {
      final body = AddShortMaster.buildUpdateRequestBody(
        existing: ShortDetailModel.fromJson({'id': 1}),
        title: 't',
        description: 'd',
        category: 'c',
        creatorName: 'n',
        posterUrl: null,
        languages: const [],
        languageFiles: const {},
        totalParts: 1,
        coinsPerPart: 0,
        rentalDuration: 'One Day',
        isTrending: false,
        crew: const [],
        mediaHouseId: 3,
      );
      expect(body.containsKey('crewList'), isFalse);
    });
  });

  group('decimal price per episode', () {
    test('parsePrice accepts decimals and keeps whole numbers as int', () {
      expect(AddShortMaster.parsePrice('1.5'), 1.5);
      expect(AddShortMaster.parsePrice(' 2 '), isA<int>());
      expect(AddShortMaster.parsePrice('2.0'), 2);
      expect(AddShortMaster.parsePrice('0.25'), 0.25);
      expect(AddShortMaster.parsePrice('abc'), isNull);
      expect(AddShortMaster.parsePrice(''), isNull);
      expect(AddShortMaster.parsePrice('-1'), isNull);
    });

    test('a decimal series price from the API does not break the model', () {
      final m = ShortDetailModel.fromJson({'id': 1, 'coinsPerPart': 1.5});
      expect(m.coinsPerPart, 1.5);
    });

    testWidgets('Save Changes sends a decimal price unchanged', (tester) async {
      SharedPreferences.setMockInitialValues({
        'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo'}),
      });
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortMasterDialog(
              shortId: 1,
              shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
            ));
        await _forward(tester, 3);
        await _enter(tester, 'e.g. 1 or 1.5', '1.5');
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      final body =
          backend.body(backend.where('PUT', '/api/shortsMaster/1').single);
      expect(body['coinsPerPart'], 1.5);
    });
  });

  group('cast & crew', () {
    test('records split into cast and crew by the series crewList', () {
      final form = ShortProvider.mapShortCastRecords(
          [for (final r in _castRecords) Map<String, dynamic>.from(r)],
          crewNames: ['meena ']);
      expect(form.casts.map((m) => m['name']), ['Ravi']);
      expect(form.crews.map((m) => m['name']), ['Meena']);
      expect(form.casts.single[VideoProvider.castMemberIdKey], '5');
      expect(form.loaded.keys, {5, 6});
    });

    test('a retry links entries to records created by a failed save', () {
      final members = [
        {'name': 'Asha', 'role': 'Mary'},
        {'name': 'Ravi', 'role': 'Yeshu', VideoProvider.castMemberIdKey: '5'},
      ];
      ShortProvider.attachStoredCastIds(
        members,
        {
          5: {
            'name': 'Ravi',
            'role': 'Yeshu',
            VideoProvider.castMemberCrewKey: 'false'
          },
          9: {
            'name': 'asha',
            'role': 'MARY',
            VideoProvider.castMemberCrewKey: 'false'
          },
        },
        crew: false,
      );
      expect(members.first[VideoProvider.castMemberIdKey], '9');
    });
  });

  group('Edit Mini Series form', () {
    testWidgets(
        'opens with every saved value; a title-only edit keeps the '
        'rest and touches no cast record', (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortMasterDialog(
              shortId: 1,
              shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
            ));
        expect(find.text('Edit Mini Series'), findsOneWidget);
        // Step 1: languages preselected.
        expect(find.text('Step 1/6'), findsOneWidget);
        expect(find.text('English, Hindi'), findsOneWidget);

        // Step 2: language-wise files.
        await _forward(tester, 1);
        expect(find.byKey(const Key('miniSeriesLanguageFile:English')),
            findsOneWidget);
        expect(find.text('en.mp3'), findsOneWidget);
        expect(find.text('No audio file'), findsOneWidget); // Hindi

        // Step 3: basic information.
        await _forward(tester, 1);
        expect(_fieldText(tester, 'Enter mini series title'),
            'Yeshu – A Divine Tale');
        expect(
            _fieldText(
                tester, 'Enter a short description (at least 10 characters)'),
            'A divine journey of faith and hope.');
        expect(_fieldText(tester, 'Enter creator name'), 'Nitin Sir');
        // Not one of the genres: shown as "Other" + custom category.
        expect(_fieldText(tester, 'Enter category (e.g. Inspirational)'),
            'Inspirational');

        // Step 4: configuration.
        await _forward(tester, 1);
        expect(_fieldText(tester, 'e.g. 7'), '7');
        expect(_fieldText(tester, 'e.g. 1 or 1.5'), '1');
        expect(find.text('Seven Days'), findsOneWidget);

        // Step 5: cast & crew.
        await _forward(tester, 1);
        expect(find.text('Added Casts (1)'), findsOneWidget);
        expect(find.text('Added Crews (1)'), findsOneWidget);

        // Step 6: review, incl. system fields.
        await tester.tap(find.byKey(const Key('miniSeriesStepNext')));
        await tester.pumpAndSettle();
        expect(find.text('Step 6/6'), findsOneWidget);
        expect(find.text('APPROVED'), findsOneWidget);
        expect(find.text('Ravi (Yeshu)'), findsOneWidget);

        // Back to Basic Information, change only the title.
        await _back(tester, 3);
        await _enter(tester, 'Enter mini series title', 'Yeshu – Part One');
        await tester.tap(find.byKey(const Key('miniSeriesSave'))); // Save
        await tester.pumpAndSettle();
      }, () => backend.client);

      final puts = backend.where('PUT', '/api/shortsMaster/1');
      expect(puts, hasLength(1));
      final body = backend.body(puts.single);
      expect(body['title'], 'Yeshu – Part One');
      expect(body['languageList'], [
        {'fileUrl': 'https://cdn/audio/en.mp3', 'language': 'English'},
        {'fileUrl': '', 'language': 'Hindi'},
      ]);
      expect(body['posterUrl'], 'https://cdn/poster.jpeg');
      expect(body['approvalStatus'], 'APPROVED');
      expect(body['viewCount'], 12);
      expect(body['crewList'], ['Meena']);
      // Unchanged cast: no cast writes at all.
      expect(backend.where('PUT', '/api/Cast/Update'), isEmpty);
      expect(backend.where('POST', '/api/saveCast'), isEmpty);
      expect(backend.where('DELETE', '/api/deleteCastBy'), isEmpty);
      // Saved: dialog closed with the backend message.
      expect(find.text('Edit Mini Series'), findsNothing);
      expect(find.text('Short updated successfully'), findsOneWidget);
    });

    testWidgets('cast edits update, remove and add without duplicates',
        (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortMasterDialog(
              shortId: 1,
              shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
            ));
        await _forward(tester, 4);
        // Edit Ravi's role.
        await tester.tap(find.byKey(const Key('miniSeriesEditCast:0')));
        await tester.pumpAndSettle();
        expect(_fieldText(tester, 'Enter cast name'), 'Ravi');
        expect(find.text('Update Cast'), findsOneWidget);
        await _enter(tester, 'Enter cast role', 'Jesus');
        await tester.tap(find.text('Update Cast'));
        await tester.pumpAndSettle();

        // Add Asha, then try to add her again.
        for (var i = 0; i < 2; i++) {
          await _enter(tester, 'Enter cast name', 'Asha');
          await _enter(tester, 'Enter cast role', 'Mary');
          await tester.tap(find.text('Add Cast'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Asha is already added as Mary.'), findsOneWidget);
        await tester.tap(find.text('Clear Draft').first);
        await tester.pumpAndSettle();
        expect(find.text('Added Casts (2)'), findsOneWidget);

        // Remove crew member Meena.
        await tester.ensureVisible(find.byTooltip('Remove').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Remove').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('miniSeriesSave'))); // Save
        await tester.pumpAndSettle();
      }, () => backend.client);

      final updates = backend.where('PUT', '/api/Cast/Update');
      expect(updates, hasLength(1));
      expect(backend.body(updates.single), containsPair('castId', 5));
      expect(backend.body(updates.single), containsPair('role', 'Jesus'));
      expect(backend.body(updates.single), containsPair('shortId', 1));
      expect(backend.where('DELETE', '/api/deleteCastBy/6'), hasLength(1));
      final creates = backend.where('POST', '/api/saveCast');
      expect(creates, hasLength(1));
      expect(
          backend.body(creates.single),
          allOf(containsPair('name', 'Asha'), containsPair('shortId', 1),
              containsPair('castId', 0)));
      // The removed crew name is gone from crewList too.
      expect(
          backend.body(
              backend.where('PUT', '/api/shortsMaster/1').single)['crewList'],
          isEmpty);
    });

    testWidgets('a failed update shows the backend message and keeps the form',
        (tester) async {
      final backend = _Backend()
        ..masterPut = (_) =>
            _json({'success': false, 'message': 'Title already exists'}, 409);
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortMasterDialog(
              shortId: 1,
              shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
            ));
        await _forward(tester, 2);
        await _enter(tester, 'Enter mini series title', 'Duplicate');
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      expect(find.text('Title already exists'), findsOneWidget);
      expect(find.text('Edit Mini Series'), findsOneWidget);
      expect(_fieldText(tester, 'Enter mini series title'), 'Duplicate');
      expect(backend.where('POST', '/api/saveCast'), isEmpty);
    });

    testWidgets('total episodes cannot drop below the episodes already added',
        (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortMasterDialog(
              shortId: 1,
              shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
            ));
        await _forward(tester, 3);
        await _enter(tester, 'e.g. 7', '1');
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      expect(
          find.text(
              'Total episodes cannot be less than the 2 episodes already added'),
          findsOneWidget);
      expect(backend.where('PUT', '/api/shortsMaster'), isEmpty);
    });

    for (final size in const [
      Size(1440, 900),
      Size(1024, 768),
      Size(400, 820)
    ]) {
      testWidgets(
          'edit steps render without overflow at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        final backend = _Backend();
        await http.runWithClient(() async {
          await _pump(
              tester,
              EditShortMasterDialog(
                shortId: 1,
                shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
              ),
              size: size);
          for (var i = 0; i < 5; i++) {
            expect(tester.takeException(), isNull);
            await tester.tap(find.byKey(const Key('miniSeriesStepNext')));
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        }, () => backend.client);
      });
    }
  });

  group('Edit Short Part', () {
    final listed = ShortPartModel.fromJson({
      'partId': '11',
      'partNumber': 1,
      'title': 'Episode 1',
      'coins': 1,
      'videoUrl':
          'https://d3vbkzy3heipvb.cloudfront.net/output/episode_1/episode_1.m3u8',
      'thumbnail': 'https://cdn/thumb.jpeg',
      'durationSec': 116,
      'views': 40,
      'likes': 7,
      'isFreePreview': true,
    });
    Map<String, dynamic> record() => {
          'id': 11,
          'shortId': 1,
          'partNumber': 1,
          'title': 'Episode 1',
          'description': 'The beginning.',
          'coins': 1,
          'videoUrl':
              'https://d3vbkzy3heipvb.cloudfront.net/output/episode_1/episode_1.m3u8',
          'thumbnail': 'https://cdn/thumb.jpeg',
          'audioFileUrl': 'https://cdn/audio/ep1.mp3',
          'subtitleFileUrl': 'https://cdn/sub/ep1.vtt',
          'durationSec': 116,
          'views': 40,
          'likes': 7,
          'isFreePreview': true,
        };

    test('validation keeps episode numbers unique and within the series', () {
      String? v(String n) => EditShortPartDialog.validate(
          title: 'T',
          partNumber: n,
          coins: '1',
          videoUrl: 'u',
          otherPartNumbers: [2, 3],
          totalParts: 7);
      expect(v('1'), isNull);
      expect(v('2'), 'Episode 2 already exists. Choose another number.');
      expect(v('8'), contains("series' 7 episodes"));
      expect(v('0'), 'Please enter a valid episode number.');
    });

    test('without the full record, unknown fields are left out, not nulled',
        () {
      final body = EditShortPartDialog.buildUpdateBody(
        original: listed,
        shortId: 1,
        fullRecordLoaded: false,
        title: 'Episode 1',
        description: '',
        partNumber: 1,
        coins: 1,
        videoUrl: listed.videoUrl!,
        thumbnail: listed.thumbnail,
        audioFileUrl: null,
        subtitleFileUrl: null,
        newDurationSec: null,
        isFreePreview: true,
      );
      expect(body.containsKey('description'), isFalse);
      expect(body.containsKey('audioFileUrl'), isFalse);
      expect(body.containsKey('subtitleFileUrl'), isFalse);
      expect(body['durationSec'], 116);
      expect(body['views'], 40);
      expect(body['likes'], 7);
    });

    testWidgets(
        'opens with the full record; a title-only edit keeps the '
        'video and every other field', (tester) async {
      final backend = _Backend()..partRecord = record();
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortPartDialog(
                shortId: 1,
                part: listed,
                totalParts: 7,
                otherPartNumbers: const [2]));
        expect(find.text('Edit Episode'), findsOneWidget);
        expect(_fieldText(tester, 'Enter episode title'), 'Episode 1');
        expect(
            _fieldText(tester, 'Enter episode description'), 'The beginning.');
        expect(find.text('Current video'), findsOneWidget);
        expect(find.textContaining('episode_1.m3u8'), findsOneWidget);
        expect(find.text('ep1.mp3'), findsOneWidget);
        expect(find.text('ep1.vtt'), findsOneWidget);
        expect(find.text('Replace Video'), findsOneWidget);

        await _enter(tester, 'Enter episode title', 'Episode 1 – The Call');
        await tester.tap(find.byKey(const Key('editPartSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);

      final puts = backend.where('PUT', '/api/short-parts/11');
      expect(puts, hasLength(1));
      expect(backend.body(puts.single), {
        'id': 11,
        'shortId': 1,
        'partNumber': 1,
        'title': 'Episode 1 – The Call',
        'description': 'The beginning.',
        'coins': 1,
        'videoUrl':
            'https://d3vbkzy3heipvb.cloudfront.net/output/episode_1/episode_1.m3u8',
        'thumbnail': 'https://cdn/thumb.jpeg',
        'audioFileUrl': 'https://cdn/audio/ep1.mp3',
        'subtitleFileUrl': 'https://cdn/sub/ep1.vtt',
        'durationSec': 116,
        'isFreePreview': true,
        'views': 40,
        'likes': 7,
      });
      // No upload of any kind happened.
      expect(backend.requests.where((r) => r.url.path.contains('multipart')),
          isEmpty);
      expect(find.text('Short part updated'), findsOneWidget);
      expect(find.text('Edit Episode'), findsNothing);
      await tester.pump(const Duration(seconds: 10)); // toast timer
    });

    testWidgets(
        'a failed update shows the backend message, keeps the edits '
        'and can be retried', (tester) async {
      var attempts = 0;
      final backend = _Backend()
        ..partRecord = record()
        ..partPut = (_) => ++attempts == 1
            ? _json({'success': false, 'message': 'Part number in use'}, 400)
            : _json({'success': true, 'message': 'Short part updated'});
      await http.runWithClient(() async {
        await _pump(tester, EditShortPartDialog(shortId: 1, part: listed));
        await _enter(tester, 'Enter episode title', 'Renamed');
        await tester.tap(find.byKey(const Key('editPartSave')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Part number in use'), findsWidgets);
        expect(find.text('Edit Episode'), findsOneWidget);
        expect(_fieldText(tester, 'Enter episode title'), 'Renamed');

        await tester.tap(find.byKey(const Key('editPartSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      expect(backend.where('PUT', '/api/short-parts/11'), hasLength(2));
      expect(find.text('Edit Episode'), findsNothing);
      await tester.pump(const Duration(seconds: 10)); // toast timer
    });

    testWidgets(
        'when the full record cannot load, saving still keeps the '
        'unknown fields out of the request', (tester) async {
      final backend = _Backend(); // GET part -> 404
      await http.runWithClient(() async {
        await _pump(tester, EditShortPartDialog(shortId: 1, part: listed));
        expect(find.textContaining('could not be loaded'), findsOneWidget);
        await _enter(tester, 'Enter episode title', 'Renamed');
        await tester.tap(find.byKey(const Key('editPartSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      final body =
          backend.body(backend.where('PUT', '/api/short-parts/11').single);
      expect(body.containsKey('description'), isFalse);
      expect(body.containsKey('audioFileUrl'), isFalse);
      expect(body['videoUrl'], listed.videoUrl);
      await tester.pump(const Duration(seconds: 10)); // toast timer
    });

    for (final size in const [Size(1440, 900), Size(400, 820)]) {
      testWidgets(
          'renders without overflow at '
          '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        final backend = _Backend()..partRecord = record();
        await http.runWithClient(() async {
          await _pump(tester, EditShortPartDialog(shortId: 1, part: listed),
              size: size);
        }, () => backend.client);
        expect(tester.takeException(), isNull);
        expect(find.text('Edit Episode'), findsOneWidget);
      });
    }
  });

  group('buttons, payload and backend messages', () {
    Widget master() => EditShortMasterDialog(
          shortId: 1,
          shortDetailModel: ShortDetailModel.fromJson(_seriesJson()),
        );

    bool isUpdate(http.Request r) =>
        r.method != 'GET'; // every write (PUT / POST / DELETE)

    testWidgets('Next and Previous only navigate: no update call, values kept',
        (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(tester, master());
        await _forward(tester, 2);
        await _enter(tester, 'Enter mini series title', 'Changed title');
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const Key('miniSeriesStepNext')));
          await tester.pumpAndSettle();
        }
        expect(find.text('Step 6/6'), findsOneWidget);
        // Last step: no Next button, only Previous and Save Changes.
        expect(find.byKey(const Key('miniSeriesStepNext')), findsNothing);
        expect(find.text('Save Changes'), findsOneWidget);
        await _back(tester, 3);
        expect(find.text('Step 3/6'), findsOneWidget);
        expect(_fieldText(tester, 'Enter mini series title'), 'Changed title');
        await _back(tester, 2);
        expect(find.text('Step 1/6'), findsOneWidget);
        expect(find.text('English, Hindi'), findsOneWidget);
      }, () => backend.client);
      expect(backend.requests.where(isUpdate), isEmpty);
    });

    testWidgets(
        'a series saved without rental duration or languages still '
        'saves (root cause: Add rules blocked Save, message hidden)',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'MediaHouse': jsonEncode({'id': 3, 'mediaHouseName': 'Demo'}),
      });
      final legacy = ShortDetailModel.fromJson({
        'id': 1,
        'title': 'Old series',
        'description': 'Short',
        'poster': 'https://cdn/poster.jpeg',
        'totalParts': 3,
        'coinsPerPart': 1,
        'category': 'Drama',
        'parts': [],
      });
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(tester,
            EditShortMasterDialog(shortId: 1, shortDetailModel: legacy));
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      final puts = backend.where('PUT', '/api/shortsMaster/1');
      expect(puts, hasLength(1));
      final body = backend.body(puts.single);
      expect(body['mediaHouseId'], 3);
      // Never-set fields are not overwritten with "".
      expect(body.containsKey('rentlDuration'), isFalse);
      expect(body.containsKey('creatorName'), isFalse);
      expect(body['languageList'], isEmpty);
    });

    testWidgets('a blocking problem is shown inside the dialog',
        (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(tester, master());
        await _forward(tester, 2);
        await _enter(tester, 'Enter mini series title', '');
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      expect(
          find.descendant(
              of: find.byKey(const Key('miniSeriesFormMessage')),
              matching: find.text('Title is required')),
          findsOneWidget);
      expect(backend.where('PUT', '/api/shortsMaster'), isEmpty);
    });

    testWidgets('Save Changes in the master calls only Update Short Master',
        (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(tester, master());
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.pumpAndSettle();
      }, () => backend.client);
      final writes = backend.requests.where(isUpdate).toList();
      expect(writes.map((r) => '${r.method} ${r.url.path}'),
          ['PUT /ott/api/shortsMaster/1']);
      final body = backend.body(writes.single);
      expect(body.containsKey('id'), isFalse); // ID is in the path
      expect(body['approvedDateTime'], '2026-11-07T09:00:00Z');
    });

    testWidgets('double-clicking Save Changes sends one request',
        (tester) async {
      final backend = _Backend();
      await http.runWithClient(() async {
        await _pump(tester, master());
        await tester.tap(find.byKey(const Key('miniSeriesSave')));
        await tester.tap(find.byKey(const Key('miniSeriesSave')),
            warnIfMissed: false);
        await tester.pumpAndSettle();
      }, () => backend.client);
      expect(backend.where('PUT', '/api/shortsMaster/1'), hasLength(1));
    });

    for (final c in [
      (
        400,
        {'success': false, 'message': 'Invalid request parameters'},
        'Invalid request parameters'
      ),
      (
        400,
        {
          'timestamp': '2026-11-17T10:00:00',
          'status': 400,
          'error': 'Bad Request',
          'errors': [
            {'field': 'coinsPerPart', 'defaultMessage': 'must not be null'}
          ],
          'path': '/ott/api/shortsMaster/1'
        },
        'coinsPerPart: must not be null'
      ),
      (
        500,
        {'success': false, 'message': 'Internal error: poster missing'},
        'Internal error: poster missing'
      ),
      (409, {}, 'Mini Series conflicts with existing data (409).'),
    ]) {
      testWidgets('HTTP ${c.$1} shows "${c.$3}"', (tester) async {
        final backend = _Backend()..masterPut = (_) => _json(c.$2, c.$1);
        await http.runWithClient(() async {
          await _pump(tester, master());
          await tester.tap(find.byKey(const Key('miniSeriesSave')));
          await tester.pumpAndSettle();
        }, () => backend.client);
        expect(find.text(c.$3), findsOneWidget);
        expect(find.text('Edit Mini Series'), findsOneWidget); // kept open
      });
    }

    test('network failure, malformed body and dates', () async {
      final p = ShortProvider();
      final offline = await http.runWithClient(
          () => p.updateShortMasterWithResult({'title': 't'}, '1'),
          () => MockClient((_) async => throw http.ClientException('offline')));
      expect(offline.isSuccess, isFalse);
      expect(offline.message, contains('Could not reach the server'));

      final html = await http.runWithClient(
          () => p.updateShortPartWithResult({'title': 't'}, '11'),
          () =>
              MockClient((_) async => http.Response('<html>oops</html>', 502)));
      expect(html.isSuccess, isFalse);
      expect(html.message, 'The server could not save the Episode (HTTP 502).');

      // Jackson array / "yyyy-MM-dd HH:mm:ss" dates go back as ISO; junk is
      // left out rather than sent back unparseable.
      expect(ShortDetailModel.isoDateTime([2026, 11, 6, 10, 5]),
          '2026-11-06T10:05:00.000');
      expect(ShortDetailModel.isoDateTime('2026-11-06 10:05:00'),
          '2026-11-06T10:05:00');
      expect(ShortDetailModel.isoDateTime('not a date'), isNull);
    });

    testWidgets(
        'episode: Save Changes without edits still calls only Update '
        'Short Part, with the existing video', (tester) async {
      final backend = _Backend()
        ..partRecord = {
          'id': 11,
          'shortId': 1,
          'partNumber': 1,
          'title': 'Episode 1',
          'coins': 1,
          'videoUrl': 'https://cdn/ep1.m3u8',
          'durationSec': 60,
          'isFreePreview': false,
        };
      await http.runWithClient(() async {
        await _pump(
            tester,
            EditShortPartDialog(
                shortId: 1,
                part: ShortPartModel.fromJson(
                    {'partId': '11', 'partNumber': 1, 'title': 'Episode 1'})));
        await tester.tap(find.byKey(const Key('editPartSave')));
        await tester.tap(find.byKey(const Key('editPartSave')),
            warnIfMissed: false);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 10)); // toast timer
      }, () => backend.client);
      final writes = backend.requests.where(isUpdate).toList();
      expect(writes.map((r) => '${r.method} ${r.url.path}'),
          ['PUT /ott/api/short-parts/11']);
      expect(backend.body(writes.single)['videoUrl'], 'https://cdn/ep1.m3u8');
      expect(backend.body(writes.single)['shortId'], 1);
    });
  });
}
