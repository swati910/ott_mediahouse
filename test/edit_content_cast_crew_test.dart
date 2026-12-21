import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_house/app/provider/themeProvider.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/app/ui/pages/editMovie.dart';
import 'package:media_house/data/themes/custom_theme.dart';
import 'package:media_house/domain/entities/content.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _contentId = 7;
const _newImage = 'https://cdn.example.com/cast/new.png';
final _png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 0, 0]);

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

class _FakePicker extends FilePicker {
  final results = <FilePickerResult?>[];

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
  }) async =>
      results.isEmpty ? null : results.removeAt(0);
}

/// Fake backend for the Edit Content page's cast & crew.
class _Backend {
  _Backend({this.deleteStatus = 200, this.deleteBody});

  final int deleteStatus;
  final Map<String, dynamic>? deleteBody;
  final updates = <Map<String, dynamic>>[];
  final deletes = <String>[];
  final uploads = <String>[];
  int castFetches = 0;

  MockClient client() => MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith('/api/ContentList/getById')) {
          return _json({
            'success': true,
            'data': {
              'ContentList': {
                'id': _contentId,
                'title': 'Server Title',
                'type': 'MOVIE',
              }
            }
          });
        }
        if (p.endsWith('/api/Cast/getByContentId')) {
          castFetches++;
          return _json({
            'success': true,
            'data': {
              'cast': [
                {
                  'castId': 41,
                  'contentId': _contentId,
                  'name': 'Asha',
                  'role': '',
                  'description': 'Lead actor',
                  'image': '',
                  'seasonId': 0,
                },
                {
                  'castId': 42,
                  'contentId': _contentId,
                  'name': 'Ravi',
                  'role': 'Director',
                  'description': '',
                  'image': '',
                  'seasonId': 0,
                  'isCrew': true,
                },
              ]
            }
          });
        }
        if (p.endsWith('/api/Cast/Update')) {
          updates.add(jsonDecode(r.body) as Map<String, dynamic>);
          return _json({'success': true, 'message': 'Cast updated'});
        }
        if (p.contains('/api/deleteCastBy/')) {
          expect(r.method, 'DELETE');
          deletes.add(p.split('/').last);
          return _json(deleteBody ?? {'success': true}, deleteStatus);
        }
        if (p.endsWith('/api/documents/upload')) {
          uploads.add(p);
          return _json({
            'success': true,
            'data': {'fileUrl': _newImage}
          });
        }
        return _json({'message': 'not found'}, 404);
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePicker picker;
  setUp(() {
    picker = _FakePicker();
    FilePicker.platform = picker;
  });

  /// Pumps the Edit Content page. Errors not under test are ignored:
  /// network images, and the page's existing "notify during build" from
  /// `disposeData()` in `initState`.
  Future<VideoProvider> pump(WidgetTester tester, _Backend b) async {
    tester.view.physicalSize = const Size(1400, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      final text = d.toString();
      if (d.library == 'image resource service') return;
      if (text.contains('setState() or markNeedsBuild() called during build') &&
          text.contains('VideoProvider')) {
        return;
      }
      previous?.call(d);
    };
    addTearDown(() => FlutterError.onError = previous);
    SharedPreferences.setMockInitialValues({});
    final provider = VideoProvider();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: provider),
        ChangeNotifierProvider(create: (_) => ThemeProvider(isDark: false)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: EditVideoMovie(
          movie: Content(id: _contentId, type: 'MOVIE', title: 'T'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return provider;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  }

  Finder dialogField(String label) => find.byWidgetPredicate((w) =>
      w is TextField &&
      (w.decoration?.labelText ?? '').startsWith(label));

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets(
      'edit cast opens the edit dialog, saves with the Update API and '
      'updates the row in place (unsaved form data kept)', (tester) async {
    final b = _Backend();
    await http.runWithClient(() async {
      final provider = await pump(tester, b);
      provider.titleController.text = 'Unsaved title';
      provider.crewNameController.text = 'Draft crew';

      await tapKey(tester, 'castEditButton:0');
      expect(find.text('Edit Cast & Crew'), findsOneWidget);
      // Prefilled with the stored member.
      expect(find.widgetWithText(TextField, 'Asha'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Lead actor'), findsOneWidget);

      await tester.enterText(dialogField('Name'), 'Asha Rao');
      await tapKey(tester, 'castEditUpdate');

      expect(b.updates.single, {
        'castId': 41,
        'contentId': _contentId,
        'description': 'Lead actor',
        'image': '',
        'name': 'Asha Rao',
        'role': '',
        'seasonId': 0,
        'shortId': 0,
      });
      expect(find.text('Edit Cast & Crew'), findsNothing);
      expect(find.text('Asha Rao'), findsOneWidget);
      expect(provider.pendingCasts.single['name'], 'Asha Rao');
      // No reload: other unsaved data is untouched.
      expect(b.castFetches, 1);
      expect(provider.titleController.text, 'Unsaved title');
      expect(provider.crewNameController.text, 'Draft crew');
      expect(provider.pendingCrews.single['name'], 'Ravi');
      await finish(tester);
    }, b.client);
  });

  testWidgets('edit crew with a new profile image', (tester) async {
    final b = _Backend();
    picker.results.add(FilePickerResult(
        [PlatformFile(name: 'ravi.png', size: _png.length, bytes: _png)]));
    await http.runWithClient(() async {
      final provider = await pump(tester, b);
      await tapKey(tester, 'crewEditButton:0');
      expect(find.widgetWithText(TextField, 'Director'), findsOneWidget);
      await tapKey(tester, 'castEditPickImage');
      expect(b.uploads, hasLength(1));
      await tapKey(tester, 'castEditUpdate');
      expect(b.updates.single['castId'], 42);
      expect(b.updates.single['image'], _newImage);
      expect(b.updates.single['role'], 'Director');
      expect(provider.pendingCrews.single['image'], _newImage);
      await finish(tester);
    }, b.client);
  });

  for (final crew in [false, true]) {
    final kind = crew ? 'crew' : 'cast';
    final id = crew ? '42' : '41';
    final name = crew ? 'Ravi' : 'Asha';
    final other = crew ? 'Asha' : 'Ravi';

    testWidgets('delete $kind asks first, then deletes only that record',
        (tester) async {
      final b = _Backend();
      await http.runWithClient(() async {
        final provider = await pump(tester, b);
        await tapKey(tester, '${kind}DeleteButton:0');
        expect(find.text('Remove $kind member?'), findsOneWidget);
        expect(b.deletes, isEmpty); // nothing before confirmation
        await tapKey(tester, 'castDeleteConfirm');
        expect(b.deletes, [id]);
        expect(find.text(name), findsNothing);
        expect(find.text(other), findsOneWidget);
        expect(
            (crew ? provider.pendingCrews : provider.pendingCasts), isEmpty);
        await finish(tester);
      }, b.client);
    });
  }

  testWidgets('cancelling the delete confirmation keeps the member',
      (tester) async {
    final b = _Backend();
    await http.runWithClient(() async {
      await pump(tester, b);
      await tapKey(tester, 'castDeleteButton:0');
      await tapKey(tester, 'castDeleteCancel');
      expect(b.deletes, isEmpty);
      expect(find.text('Asha'), findsOneWidget);
      await finish(tester);
    }, b.client);
  });

  testWidgets('a failed delete shows the server message and keeps the row',
      (tester) async {
    final b = _Backend(
        deleteStatus: 200,
        deleteBody: {'success': false, 'message': 'Cast is in use'});
    await http.runWithClient(() async {
      final provider = await pump(tester, b);
      await tapKey(tester, 'castDeleteButton:0');
      await tester.tap(find.byKey(const Key('castDeleteConfirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(b.deletes, ['41']);
      expect(find.text('Cast is in use'), findsOneWidget);
      expect(provider.pendingCasts.single['name'], 'Asha');
      await finish(tester);
    }, b.client);
  });

  testWidgets(
      'an entry not saved yet: Edit loads it into the form, Delete removes '
      'it without any API call', (tester) async {
    final b = _Backend();
    await http.runWithClient(() async {
      final provider = await pump(tester, b);
      // Add Cast & Crew (queue) still works.
      provider.castNameController.text = 'Meera';
      await tester.ensureVisible(find.text('Add Cast'));
      await tester.tap(find.text('Add Cast'));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(provider.pendingCasts.map((c) => c['name']), ['Asha', 'Meera']);

      await tapKey(tester, 'castEditButton:1');
      expect(find.text('Edit Cast & Crew'), findsNothing);
      expect(provider.castNameController.text, 'Meera');
      expect(provider.isEditingCast, isTrue);

      await tapKey(tester, 'castDeleteButton:1');
      await tapKey(tester, 'castDeleteConfirm');
      expect(b.deletes, isEmpty);
      expect(b.updates, isEmpty);
      expect(provider.pendingCasts.map((c) => c['name']), ['Asha']);
      await finish(tester);
    }, b.client);
  });
}
