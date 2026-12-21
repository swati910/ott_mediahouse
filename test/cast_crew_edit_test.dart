import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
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

const _contentId = 7;
const _oldImage = 'https://cdn.example.com/cast/old.png';
const _newImage = 'https://cdn.example.com/cast/new.png';
final _png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 0, 0]);

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

/// File picker returning a queued result (null = cancelled).
class _FakePicker extends FilePicker {
  final results = <FilePickerResult?>[];
  int calls = 0;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    calls++;
    expect(withData, isTrue, reason: 'web needs the bytes, not a path');
    return results.isEmpty ? null : results.removeAt(0);
  }
}

FilePickerResult _picked(String name, [Uint8List? bytes]) => FilePickerResult(
    [PlatformFile(name: name, size: (bytes ?? _png).length, bytes: bytes ?? _png)]);

/// Fake backend: content, cast list, document upload and Cast/Update.
class _Backend {
  _Backend({
    this.cast,
    this.castList = const [],
    this.upload,
    this.update,
  });

  List<Map<String, dynamic>>? cast;
  final List<String> castList;
  http.Response Function()? upload;
  Future<http.Response> Function()? update;

  final uploads = <http.Request>[];
  final updates = <Map<String, dynamic>>[];
  final saves = <Map<String, dynamic>>[];
  int castFetches = 0;

  MockClient client() => MockClient((r) async {
        final path = r.url.path;
        if (path.endsWith('/api/ContentList/getById')) {
          return _json({
            'success': true,
            'data': {
              'ContentList': {
                'id': _contentId,
                'title': 'Test Movie',
                'type': 'MOVIE',
                'approvalStatus': 'approved',
                'mediaHouseId': 5,
                'castList': castList,
              }
            }
          });
        }
        if (path.endsWith('/api/Cast/getByContentId')) {
          castFetches++;
          return _json({
            'success': true,
            'data': {'cast': cast ?? []}
          });
        }
        if (path.endsWith('/api/documents/upload')) {
          uploads.add(r);
          return (upload ??
              () => _json({
                    'success': true,
                    'message': 'File uploaded',
                    'data': {'fileUrl': _newImage}
                  }))();
        }
        if (path.endsWith('/api/Cast/Update')) {
          expect(r.method, 'PUT');
          final body = jsonDecode(r.body) as Map<String, dynamic>;
          updates.add(body);
          if (update != null) return update!();
          // Persist like the server does, so the refresh shows the change.
          cast = [
            for (final m in cast ?? <Map<String, dynamic>>[])
              m['castId'] == body['castId'] ? {...m, ...body} : m
          ];
          return _json({'success': true, 'message': 'Cast updated'});
        }
        if (path.endsWith('/api/saveCast')) {
          saves.add(jsonDecode(r.body) as Map<String, dynamic>);
          return _json({'success': true, 'message': 'Cast saved'});
        }
        return _json({'message': 'not found'}, 404);
      });
}

Map<String, dynamic> _member(int id, String name, String role,
        {String image = '', bool crew = false}) =>
    {
      'castId': id,
      'contentId': _contentId,
      'name': name,
      'role': role,
      'description': 'About $name',
      'image': image,
      'seasonId': 0,
      if (crew) 'isCrew': true,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePicker picker;
  setUp(() {
    picker = _FakePicker();
    FilePicker.platform = picker;
  });

  // ------------------------------------------------------------ pure logic
  group('validateCastImage', () {
    test('accepts jpg/jpeg/png/webp with bytes, any case', () {
      for (final n in ['a.jpg', 'a.JPEG', 'a.png', 'a.webp']) {
        expect(
            VideoProvider.validateCastImage(
                PlatformFile(name: n, size: 3, bytes: _png)),
            isNull,
            reason: n);
      }
    });

    test('rejects other formats and unreadable files', () {
      expect(
          VideoProvider.validateCastImage(
              PlatformFile(name: 'a.gif', size: 3, bytes: _png)),
          contains('Unsupported image format (.gif)'));
      expect(
          VideoProvider.validateCastImage(
              PlatformFile(name: 'noext', size: 3, bytes: _png)),
          contains('Unsupported image format'));
      expect(
          VideoProvider.validateCastImage(
              PlatformFile(name: 'a.png', size: 0, bytes: Uint8List(0))),
          contains('could not be read'));
    });
  });

  group('parseImageUploadResponse', () {
    test('success → data.fileUrl', () {
      final r = VideoProvider.parseImageUploadResponse(
          200, jsonEncode({'success': true, 'data': {'fileUrl': _newImage}}));
      expect(r.isSuccess, isTrue);
      expect(r.url, _newImage);
    });

    test('errors carry the backend message, never a URL', () {
      final cases = {
        VideoProvider.parseImageUploadResponse(
            500, jsonEncode({'message': 'Storage error'})): 'Storage error',
        VideoProvider.parseImageUploadResponse(
            200, jsonEncode({'success': false, 'message': 'Bad file'})):
            'Bad file',
        VideoProvider.parseImageUploadResponse(413, ''): 'too large',
        VideoProvider.parseImageUploadResponse(
            200, jsonEncode({'success': true, 'data': {}})): 'no image URL',
        VideoProvider.parseImageUploadResponse(502, '<html>'): 'HTTP 502',
      };
      cases.forEach((result, text) {
        expect(result.isSuccess, isFalse);
        expect(result.url, isNull);
        expect(result.error, contains(text));
      });
    });
  });

  test('uploadCastImage sends multipart field "file" from the picked bytes',
      () async {
    SharedPreferences.setMockInitialValues({});
    final b = _Backend();
    await http.runWithClient(() async {
      final result = await VideoProvider()
          .uploadCastImage(PlatformFile(name: 'p.png', size: 10, bytes: _png));
      expect(result.url, _newImage);
    }, b.client);
    final req = b.uploads.single;
    expect(req.method, 'POST');
    expect(req.headers['content-type'], startsWith('multipart/form-data'));
    final body = latin1.decode(req.bodyBytes);
    expect(body, contains('name="file"; filename="p.png"'));
  });

  // ------------------------------------------------------------- dialog
  /// Runs [body] with [b] as the HTTP backend. The overview tab's revenue
  /// graph (not under test) reads a web-only JS global that throws an
  /// UnimplementedError on the test VM; only that error is ignored.
  Future<void> withBackend(_Backend b, Future<void> Function() body) {
    final done = Completer<void>();
    runZonedGuarded(() async {
      await http.runWithClient(body, b.client);
      done.complete();
    }, (error, stack) {
      if (error is UnimplementedError &&
          '$stack'.contains('universal_html')) {
        return;
      }
      if (!done.isCompleted) done.completeError(error, stack);
    });
    return done.future;
  }

  Future<void> pump(WidgetTester tester, _Backend b) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Not under test: network images cannot load in tests, and the
    // overview revenue graph uses a web-only JS shim.
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.library == 'image resource service') return;
      if (d.exception is UnimplementedError &&
          '${d.stack}'.contains('universal_html')) {
        return;
      }
      // Syncfusion teardown quirk (see analytics_theme_test.dart).
      final text = d.toString();
      if (text.contains('A disposed RenderObject was mutated') &&
          text.contains('RenderChartFadeTransition')) {
        return;
      }
      previous?.call(d);
    };
    addTearDown(() => FlutterError.onError = previous);
    SharedPreferences.setMockInitialValues({
      SharedPreferencesConstant.currentMediaHouse: jsonEncode({'id': 5}),
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => VideoProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider(isDark: false)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const MovieDetailsPage(movieId: _contentId),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openEdit(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    expect(find.text('Edit Cast & Crew'), findsOneWidget);
  }

  Future<void> tapUpdate(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('castEditUpdate')));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  }

  /// Lets toasts expire and unmounts the page (and its chart) while the
  /// error filter installed by [pump] is still active.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox());
  }

  /// TextField whose label starts with [label] (role is required, marked
  /// with *, only for crew).
  Finder field(String label) => find.byWidgetPredicate((w) =>
      w is TextField &&
      (w.decoration?.labelText ?? '')
          .startsWith(label.replaceAll(' *', '')));

  for (final crew in [false, true]) {
    final kind = crew ? 'crew' : 'cast';

    testWidgets('$kind: edit details without changing the image keeps it',
        (tester) async {
      final b = _Backend(cast: [
        _member(41, 'Asha', crew ? 'Director' : 'Lead', image: _oldImage,
            crew: crew),
        _member(42, 'Ravi', 'Villain'),
      ]);
      await withBackend(b, () async {
        await pump(tester, b);
        await openEdit(tester, 'castEditButton:0');
        await tester.enterText(field('Role / Designation *'), 'Producer');
        await tapUpdate(tester);
        expect(b.uploads, isEmpty);
        expect(b.updates.single, {
          'castId': 41,
          'contentId': _contentId,
          'description': 'About Asha',
          'image': _oldImage,
          'name': 'Asha',
          'role': 'Producer',
          'seasonId': 0,
          'shortId': 0,
        });
        // Dialog closed and the list was refreshed from the server.
        expect(find.text('Edit Cast & Crew'), findsNothing);
        expect(b.castFetches, 2);
        expect(find.text('Producer'), findsOneWidget);
        expect(find.text('Villain'), findsOneWidget); // other member intact
        await finish(tester);
      });
    });

    testWidgets('$kind: upload an image where there was none', (tester) async {
      final b = _Backend(
          cast: [_member(41, 'Asha', 'Lead', crew: crew)]);
      picker.results.add(_picked('face.png'));
      await withBackend(b, () async {
        await pump(tester, b);
        await openEdit(tester, 'castEditButton:0');
        await tester.tap(find.byKey(const Key('castEditPickImage')));
        await tester.pumpAndSettle();
        // Previewed from the picked bytes and uploaded at once.
        final avatar = tester
            .widget<CircleAvatar>(find.byKey(const Key('castEditAvatar')));
        expect(avatar.backgroundImage, isA<MemoryImage>());
        expect(b.uploads, hasLength(1));
        expect(find.text('New image uploaded. Click Update to save.'),
            findsOneWidget);
        await tapUpdate(tester);
        expect(b.updates.single['image'], _newImage);
        expect(b.updates.single['castId'], 41);
        expect(find.text('Edit Cast & Crew'), findsNothing);
        await finish(tester);
      });
    });
  }

  testWidgets('replace an existing image together with other details',
      (tester) async {
    final b = _Backend(cast: [_member(41, 'Asha', 'Lead', image: _oldImage)]);
    picker.results.add(_picked('new.webp'));
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:0');
      await tester.enterText(field('Name *'), 'Asha Rao');
      await tester.tap(find.byKey(const Key('castEditPickImage')));
      await tester.pumpAndSettle();
      await tapUpdate(tester);
      expect(b.uploads, hasLength(1));
      expect(b.updates.single['image'], _newImage);
      expect(b.updates.single['name'], 'Asha Rao');
      expect(find.text('Asha Rao'), findsOneWidget);
      await finish(tester);
    });
  });

  testWidgets('cancelling image selection changes nothing', (tester) async {
    final b = _Backend(cast: [_member(41, 'Asha', 'Lead', image: _oldImage)]);
    picker.results.add(null);
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:0');
      await tester.tap(find.byKey(const Key('castEditPickImage')));
      await tester.pumpAndSettle();
      expect(picker.calls, 1);
      expect(b.uploads, isEmpty);
      final avatar =
          tester.widget<CircleAvatar>(find.byKey(const Key('castEditAvatar')));
      expect((avatar.backgroundImage as NetworkImage).url, _oldImage);
      await tapUpdate(tester);
      expect(b.updates.single['image'], _oldImage);
      await finish(tester);
    });
  });

  testWidgets('unsupported format is rejected without uploading',
      (tester) async {
    final b = _Backend(cast: [_member(41, 'Asha', 'Lead')]);
    picker.results.add(_picked('anim.gif'));
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:0');
      await tester.tap(find.byKey(const Key('castEditPickImage')));
      await tester.pumpAndSettle();
      expect(b.uploads, isEmpty);
      expect(find.byKey(const Key('castEditImageError')), findsOneWidget);
      expect(find.textContaining('Unsupported image format (.gif)'),
          findsOneWidget);
      await finish(tester);
    });
  });

  testWidgets(
      'upload failure shows the backend error and blocks the save '
      '(no false success)', (tester) async {
    final b = _Backend(
      cast: [_member(41, 'Asha', 'Lead', image: _oldImage)],
      upload: () => _json({'message': 'Storage unavailable'}, 500),
    );
    picker.results.add(_picked('new.png'));
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:0');
      await tester.tap(find.byKey(const Key('castEditPickImage')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Storage unavailable'), findsOneWidget);

      await tapUpdate(tester); // retries the upload, which fails again
      expect(b.uploads, hasLength(2));
      expect(b.updates, isEmpty);
      expect(find.byKey(const Key('castEditFormError')), findsOneWidget);
      expect(find.text('Edit Cast & Crew'), findsOneWidget);
      expect(find.text('Cast updated successfully'), findsNothing);

      // "Keep current image" saves the other details with the old image.
      await tester.tap(find.byKey(const Key('castEditDiscardImage')));
      await tester.pumpAndSettle();
      await tapUpdate(tester);
      expect(b.updates.single['image'], _oldImage);
      await finish(tester);
    });
  });

  testWidgets('Update API rejection shows its message and keeps the dialog',
      (tester) async {
    final b = _Backend(
      cast: [_member(41, 'Asha', 'Lead')],
      update: () async =>
          _json({'success': false, 'message': 'Cast not found'}),
    );
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:0');
      await tapUpdate(tester);
      expect(b.updates, hasLength(1));
      expect(
          find.descendant(
              of: find.byKey(const Key('castEditFormError')),
              matching: find.text('Cast not found'),
              matchRoot: true),
          findsOneWidget);
      expect(find.text('Edit Cast & Crew'), findsOneWidget);
      expect(b.castFetches, 1); // no refresh after a failure
      await finish(tester);
    });
  });

  testWidgets('a second Update while saving does not submit twice',
      (tester) async {
    final pending = Completer<http.Response>();
    final b = _Backend(
      cast: [_member(41, 'Asha', 'Lead')],
      update: () => pending.future,
    );
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:0');
      await tester.tap(find.byKey(const Key('castEditUpdate')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('castEditUpdate')),
          warnIfMissed: false);
      await tester.pump();
      pending.complete(_json({'success': true}));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(b.updates, hasLength(1));
      await finish(tester);
    });
  });

  testWidgets('legacy names without a cast record are not sent to Update',
      (tester) async {
    final b = _Backend(cast: [], castList: ['Old Name']);
    await withBackend(b, () async {
      await pump(tester, b);
      await openEdit(tester, 'castEditButton:legacy:0');
      await tapUpdate(tester);
      expect(b.updates, isEmpty);
      expect(find.textContaining('has no cast record'), findsOneWidget);
      await finish(tester);
    });
  });

  testWidgets('Add Cast & Crew still uploads the image and saves it',
      (tester) async {
    final b = _Backend(cast: []);
    picker.results.add(_picked('face.jpg'));
    await withBackend(b, () async {
      await pump(tester, b);
      await tester.ensureVisible(find.text('Add Cast & Crew'));
      await tester.tap(find.text('Add Cast & Crew'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Name *'), 'Meera');
      await tester.enterText(field('Role / Designation *'), 'Writer');
      await tester.tap(find.byIcon(Icons.camera_alt).last);
      await tester.pumpAndSettle();
      expect(b.uploads, hasLength(1));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add').last);
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(b.saves.single['image'], _newImage);
      expect(b.saves.single['name'], 'Meera');
      await finish(tester);
    });
  });
}
