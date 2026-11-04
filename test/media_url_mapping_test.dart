import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/upload/s3_multipart_upload_service.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/domain/entities/content.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_html/html.dart' as html;

const _oldPoster1 = 'https://cdn.example.com/posters/old_p1.jpg';
const _oldPoster2 = 'https://cdn.example.com/posters/old_p2.jpg';
const _oldPoster3 = 'https://cdn.example.com/posters/old_p3.jpg';
const _oldTrailer = 'https://cdn.example.com/input/42/old_trailer.mp4';
const _oldTeaser = 'https://cdn.example.com/input/42/old_teaser.mp4';
const _oldMovie = 'https://cdn.example.com/input/42/old_movie.mp4';

Content _existing({String type = 'MOVIE'}) => Content(
      id: 42,
      title: 'Existing',
      type: type,
      languageList: [LanguageList(language: 'Hindi', fileUrl: '')],
      posterUrlList: [_oldPoster1, _oldPoster2, _oldPoster3],
      trailerUrl: _oldTrailer,
      teaserUrl: _oldTeaser,
      contentUrl: _oldMovie,
      subtitleLanguageList: ['https://cdn.example.com/subs/old.srt'],
    );

MultipartProgressInfo _completed(String taskId, {String videoUrl = ''}) =>
    MultipartProgressInfo(
      state: MultipartUploadState.completed,
      percentage: 100,
      uploadedBytes: 1,
      totalBytes: 1,
      completedParts: 1,
      totalParts: 1,
      speedBytesPerSec: 0,
      remainingSeconds: 0,
      localTaskId: taskId,
      videoUrl: videoUrl,
    );

String _resolve(VideoProvider p, String field) {
  final content = _existing();
  switch (field) {
    case 'trailer':
      return p.resolveEditedMediaUrl(
          field, content.trailerUrl!, p.trailerUrlController);
    case 'teaser':
      return p.resolveEditedMediaUrl(
          field, content.teaserUrl!, p.teaserUrlController);
    case 'movie':
      return p.resolveEditedMediaUrl(
          field, content.contentUrl!, p.movieUrlController);
    case 'poster1':
      return p.resolveEditedMediaUrl(field, _oldPoster1, p.poster1Controller);
    case 'poster2':
      return p.resolveEditedMediaUrl(field, _oldPoster2, p.poster2Controller);
    case 'poster3':
      return p.resolveEditedMediaUrl(field, _oldPoster3, p.poster3Controller);
  }
  throw ArgumentError(field);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Edit Content: existing URLs populate the correct fields', () {
    for (final type in ['MOVIE', 'SHORT_FILM', 'SERIES', 'MINI_SERIES']) {
      test('$type loads trailer/teaser/movie/posters into their own fields',
          () {
        final p = VideoProvider()..setValu(_existing(type: type));
        final v = p.movieVariantControllers['Hindi']!;
        expect(p.trailerUrlController.text, _oldTrailer);
        expect(v['trailer']!.text, _oldTrailer);
        expect(v['teaser']!.text, _oldTeaser);
        expect(v['movie']!.text, _oldMovie);
        expect(v['poster1']!.text, _oldPoster1);
        expect(v['poster2']!.text, _oldPoster2);
        expect(v['poster3']!.text, _oldPoster3);
      });
    }
  });

  group('Edit Content: payload URL resolution', () {
    test('edit without uploading files keeps every existing URL', () {
      final p = VideoProvider()..setValu(_existing());
      for (final f in [
        'trailer',
        'teaser',
        'movie',
        'poster1',
        'poster2',
        'poster3'
      ]) {
        expect(_resolve(p, f), isNotEmpty, reason: f);
      }
      expect(_resolve(p, 'trailer'), _oldTrailer);
      expect(_resolve(p, 'movie'), _oldMovie);
      expect(_resolve(p, 'poster1'), _oldPoster1);
      expect(p.resolveEditedSubtitleList(),
          ['https://cdn.example.com/subs/old.srt']);
    });

    test('replacing the trailer only updates trailerUrl', () {
      final p = VideoProvider()..setValu(_existing());
      const newTrailer = 'https://cdn.example.com/input/42/new_trailer.mp4';
      p.movieVariantController('Hindi', 'trailer').text = newTrailer;
      p.trailerUrlController.text = newTrailer;

      expect(_resolve(p, 'trailer'), newTrailer);
      expect(_resolve(p, 'movie'), _oldMovie);
      expect(_resolve(p, 'teaser'), _oldTeaser);
      expect(_resolve(p, 'poster1'), _oldPoster1);
    });

    test(
        'replacing a poster via the per-language tile reaches posterUrlList '
        '(previously the old poster was re-sent)', () {
      final p = VideoProvider()..setValu(_existing());
      const newPoster = 'https://cdn.example.com/posters/new_p2.jpg';
      // Simulate a variant-only write (the pre-fix behaviour of the tile).
      p.movieVariantController('Hindi', 'poster2').text = newPoster;

      expect(_resolve(p, 'poster2'), newPoster);
      expect(_resolve(p, 'poster1'), _oldPoster1);
      expect(_resolve(p, 'poster3'), _oldPoster3);
      expect(_resolve(p, 'trailer'), _oldTrailer);
    });

    test('deleting the trailer sends an empty trailerUrl only', () {
      final p = VideoProvider()..setValu(_existing());
      p.clearMovieVariant('Hindi', 'trailer');

      expect(_resolve(p, 'trailer'), isEmpty);
      expect(_resolve(p, 'movie'), _oldMovie);
      expect(_resolve(p, 'teaser'), _oldTeaser);
    });

    test('replacing the subtitle file sends the new subtitle URL', () {
      final p = VideoProvider()..setValu(_existing());
      p.movieVariantController('Hindi', 'subtitle').text =
          'https://cdn.example.com/subs/new.srt';
      expect(p.resolveEditedSubtitleList(),
          ['https://cdn.example.com/subs/new.srt']);
    });
  });

  group('Multipart uploads map to the right field', () {
    html.File videoFile(String name) => _FakeVideoFile(name);

    test('a trailer upload abandoned on a previous form is ignored', () async {
      final p = VideoProvider();
      p.setSelectedLanguages(['Hindi']);
      // Start but don't await: the network part fails in tests; we drive the
      // completion callback by hand.
      // ignore: unawaited_futures
      p
          .startTrailerMultipartUpload(
            file: videoFile('old_trailer.mp4'),
            contentId: '1001',
            taskId: 'trailer_old',
            language: 'Hindi',
            field: 'trailer',
          )
          .catchError((_) {});
      final staleTask = p.trailerUploadTask!;

      // User opens Edit for another content: form reset + populate.
      p.disposeData();
      p.setValu(_existing());

      staleTask.onProgress!(_completed('trailer_old',
          videoUrl: 'https://cdn.example.com/input/1001/stale_trailer.mp4'));

      expect(p.trailerUrlController.text, _oldTrailer);
      expect(p.movieVariantController('Hindi', 'trailer').text, _oldTrailer);
      expect(p.movieUrlController.text, _oldMovie);
    });

    test('trailer completion writes only trailer fields, for its language',
        () async {
      final p = VideoProvider();
      p.setSelectedLanguages(['Hindi', 'Tamil']);
      // ignore: unawaited_futures
      p
          .startTrailerMultipartUpload(
            file: videoFile('t.mp4'),
            contentId: '1001',
            taskId: 'trailer_hi',
            language: 'Hindi',
            field: 'trailer',
          )
          .catchError((_) {});
      final task = p.trailerUploadTask!;
      const url = 'https://cdn.example.com/input/1001/hindi_trailer.mp4';
      task.onProgress!(_completed('trailer_hi', videoUrl: url));

      expect(p.movieVariantController('Hindi', 'trailer').text, url);
      expect(p.trailerUrlController.text, url);
      expect(p.movieVariantController('Tamil', 'trailer').text, isEmpty);
      expect(p.movieVariantController('Hindi', 'movie').text, isEmpty);
      expect(p.movieVariantController('Hindi', 'teaser').text, isEmpty);
      expect(p.movieUrlController.text, isEmpty);
    });
  });

  group('selectPlaybackUrl', () {
    const hls =
        'https://d3vbkzy3heipvb.cloudfront.net/output/trailer_1_c484/trailer_1_c484.m3u8';

    test('uses data.videoUrl exactly as returned', () {
      final url = S3MultipartUploadTask.selectPlaybackUrl(
        data: {
          'key': 'input/21/abc/trailer_1_c484.mp4',
          'hlsUrl': 'https://cdn.example.com/other.m3u8',
          'videoUrl': hls,
        },
        body: const {},
      );
      expect(url, hls);
    });

    test('falls back to data.hlsUrl when videoUrl is empty', () {
      final url = S3MultipartUploadTask.selectPlaybackUrl(
        data: {'videoUrl': '  ', 'hlsUrl': hls},
        body: const {},
      );
      expect(url, hls);
    });

    test('never builds a URL from the S3 input key', () {
      expect(
        S3MultipartUploadTask.selectPlaybackUrl(
          data: {'key': 'input/21/abc/trailer.mp4', 'status': 'COMPLETED'},
          body: const {},
        ),
        isNull,
      );
    });
  });

  group('completionFailureMessage', () {
    test('accepts success with status COMPLETED', () {
      expect(
        S3MultipartUploadTask.completionFailureMessage(
          data: {'status': 'COMPLETED'},
          body: {'success': true},
        ),
        isNull,
      );
    });

    test('rejects success: false', () {
      expect(
        S3MultipartUploadTask.completionFailureMessage(
          data: const {},
          body: {'success': false, 'message': 'Session expired'},
        ),
        'Session expired',
      );
    });

    test('rejects a non-COMPLETED status', () {
      expect(
        S3MultipartUploadTask.completionFailureMessage(
          data: {'status': 'FAILED'},
          body: {'success': true},
        ),
        contains('FAILED'),
      );
    });
  });
}

/// `html.File` cannot be constructed on the Dart VM; the upload task only
/// needs the metadata getters for these tests.
class _FakeVideoFile implements html.File {
  _FakeVideoFile(this.name);
  @override
  final String name;
  @override
  int get size => 1;
  @override
  String get type => 'video/mp4';
  @override
  int get lastModified => 0;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
