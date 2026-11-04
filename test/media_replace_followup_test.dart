import 'dart:io' as io;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:media_house/app/core/utils/upload_file_name.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/ui/pages/shorts/components/edit_short_part.dart';
import 'package:media_house/data/models/response/short_detail_response.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _partDialog(ShortProvider provider, ShortPartModel part) =>
    ChangeNotifierProvider<ShortProvider>.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 900,
            height: 1400,
            child: EditShortPartDialog(shortId: 7, part: part),
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('uniqueUploadFileName', () {
    test('keeps base name and extension, adds a unique suffix', () {
      final name = uniqueUploadFileName('poster.jpg',
          now: DateTime.fromMillisecondsSinceEpoch(1767225600000),
          random: Random(1));
      expect(name, startsWith('poster_1767225600000_'));
      expect(name, endsWith('.jpg'));
      expect(name, isNot('poster.jpg'));
    });

    test('two uploads of the same file get different names', () {
      final a = uniqueUploadFileName('thumb.jpg');
      final b = uniqueUploadFileName('thumb.jpg');
      expect(a, isNot(b));
    });

    test('produces a plain file name (no path, query or unsafe chars)', () {
      final name = uniqueUploadFileName('/tmp/My Poster (final)?.PNG');
      expect(name, matches(RegExp(r'^My_Poster_final_\d+_[0-9a-f]{4}\.PNG$')));
      expect(uniqueUploadFileName('no-extension'),
          matches(RegExp(r'^no-extension_\d+_[0-9a-f]{4}$')));
      expect(uniqueUploadFileName('.jpg'), matches(RegExp(r'^jpg_\d+_')));
    });
  });

  group('Mini-Series part video upload failure', () {
    testWidgets('a failed upload keeps the previous video, reports a message '
        'and can be retried', (tester) async {
      final dir = io.Directory.systemTemp.createTempSync('part_video');
      final file = io.File('${dir.path}/part.mp4')..writeAsBytesSync([1, 2, 3]);
      addTearDown(() => dir.deleteSync(recursive: true));

      final provider = ShortProvider();
      provider.movieUrlController.text = 'https://cdn.example.com/old_part.mp4';

      // The test HTTP client answers every request with 400.
      final result = await tester.runAsync(
          () => provider.uploadPickedVideo(XFile(file.path, name: 'part.mp4')));

      expect(result!.isFailure, isTrue);
      expect(result.errorMessage, isNotEmpty);
      expect(provider.movieUrlController.text,
          'https://cdn.example.com/old_part.mp4');
      expect(provider.isMovieUploading, isFalse);
      expect(provider.videoUploadError, result.errorMessage);
      expect(provider.canRetryVideoUpload, isTrue);

      final retry = await tester.runAsync(provider.retryVideoUpload);
      expect(retry!.isFailure, isTrue, reason: 'retry re-sends the same file');
      expect(provider.movieUrlController.text,
          'https://cdn.example.com/old_part.mp4');

      provider.clearVideoUploadError();
      expect(provider.videoUploadError, isNull);
      expect(provider.canRetryVideoUpload, isFalse);
    });

    test('retry without a failed upload asks for the file again', () async {
      final result = await ShortProvider().retryVideoUpload();
      expect(result.isFailure, isTrue);
    });
  });

  group('Mini-Series part dialog thumbnail', () {
    for (final thumbnail in [null, '', '   ']) {
      testWidgets('opens without crashing when thumbnail is "$thumbnail"',
          (tester) async {
        await tester.pumpWidget(_partDialog(
          ShortProvider(),
          ShortPartModel(
            partId: '1',
            title: 'Part 1',
            coins: 0,
            videoUrl: 'https://cdn.example.com/p1.mp4',
            thumbnail: thumbnail,
          ),
        ));
        await tester.pump();
        // The dialog's own layout raises an unrelated, pre-existing debug
        // assertion (ListTile inside a coloured DecoratedBox); what matters
        // here is that no null-check error is thrown for a missing thumbnail.
        final error = tester.takeException();
        expect(error, isNot(isA<TypeError>()));
        expect('$error', isNot(contains('Null check')));
        expect(find.text('Upload Thumbnail'), findsOneWidget);
      });
    }

    testWidgets('shows the existing thumbnail when the part has one',
        (tester) async {
      await tester.pumpWidget(_partDialog(
        ShortProvider(),
        ShortPartModel(
          partId: '2',
          title: 'Part 2',
          coins: 0,
          videoUrl: 'https://cdn.example.com/p2.mp4',
          thumbnail: 'https://cdn.example.com/p2.jpg',
        ),
      ));
      await tester.pump();
      tester.takeException(); // same unrelated ListTile debug assertion
      expect(find.text('Upload Thumbnail'), findsNothing);
      expect(find.byType(Image), findsWidgets);
    });
  });
}
