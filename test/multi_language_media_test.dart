import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/draft/movie_draft.dart';
import 'package:media_house/app/core/upload/s3_multipart_upload_service.dart';
import 'package:media_house/app/provider/videoProvider.dart';
import 'package:media_house/domain/entities/content.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_html/html.dart' as html;

const _hiSub = 'https://cdn.example.com/subs/hindi.srt';
const _enSub = 'https://cdn.example.com/subs/english.srt';
const _poster1 = 'https://cdn.example.com/posters/p1.jpg';
const _trailer = 'https://cdn.example.com/input/42/trailer.mp4';

MultipartProgressInfo _info(
  String taskId,
  MultipartUploadState state, {
  double percentage = 0,
  String videoUrl = '',
}) =>
    MultipartProgressInfo(
      state: state,
      percentage: percentage,
      uploadedBytes: 0,
      totalBytes: 100,
      completedParts: 0,
      totalParts: 1,
      speedBytesPerSec: 0,
      remainingSeconds: 0,
      localTaskId: taskId,
      videoUrl: videoUrl,
    );

/// Starts a multipart upload for a language tile without awaiting the
/// network part (which fails in tests); returns the created task so its
/// progress callbacks can be driven by hand.
S3MultipartUploadTask _start(
  VideoProvider p,
  String language,
  String field,
  String contentId,
) {
  final file = _FakeVideoFile('${language}_$field.mp4');
  final future = switch (field) {
    'trailer' => p.startTrailerMultipartUpload(
        file: file,
        contentId: contentId,
        taskId: '${field}_${contentId}_$language',
        language: language,
        field: field),
    'teaser' => p.startTeaserMultipartUpload(
        file: file,
        contentId: contentId,
        taskId: '${field}_${contentId}_$language',
        language: language,
        field: field),
    _ => p.startPrimaryMultipartUpload(
        file: file,
        contentId: contentId,
        taskId: '${field}_${contentId}_$language',
        language: language,
        field: field),
  };
  future.catchError((_) {});
  return p.variantUploadTask(language, field)!;
}

Content _multiLanguageRecord() => Content(
      id: 42,
      title: 'Record',
      type: 'MOVIE',
      languageList: [
        LanguageList(language: 'Hindi', fileUrl: ''),
        LanguageList(language: 'English', fileUrl: ''),
      ],
      posterUrlList: [_poster1],
      trailerUrl: _trailer,
      subtitleLanguageList: [_hiSub, _enSub],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Language-specific upload progress', () {
    test('Hindi and English trailers upload in parallel independently', () {
      final p = VideoProvider()..setSelectedLanguages(['Hindi', 'English']);
      final hi = _start(p, 'Hindi', 'trailer', '101');
      final en = _start(p, 'English', 'trailer', '102');
      expect(identical(hi, en), isFalse);

      hi.onProgress!(_info('hi', MultipartUploadState.uploading, percentage: 40));
      en.onProgress!(_info('en', MultipartUploadState.uploading, percentage: 10));
      expect(p.movieVariantUploadProgress('Hindi', 'trailer'), closeTo(.4, 1e-9));
      expect(p.movieVariantUploadProgress('English', 'trailer'), closeTo(.1, 1e-9));
      expect(p.isMovieVariantUploading('Hindi', 'trailer'), isTrue);
      expect(p.isMovieVariantUploading('English', 'trailer'), isTrue);
      // Other media fields are not affected.
      expect(p.isMovieVariantUploading('Hindi', 'teaser'), isFalse);
      expect(p.isMovieVariantUploading('Hindi', 'movie'), isFalse);

      hi.onProgress!(_info('hi', MultipartUploadState.completed,
          percentage: 100,
          videoUrl: 'https://cdn.example.com/input/101/hi_trailer.mp4'));
      expect(p.movieVariantController('Hindi', 'trailer').text,
          'https://cdn.example.com/input/101/hi_trailer.mp4');
      expect(p.isMovieVariantUploading('Hindi', 'trailer'), isFalse);
      // English is still uploading and has no URL yet.
      expect(p.isMovieVariantUploading('English', 'trailer'), isTrue);
      expect(p.movieVariantController('English', 'trailer').text, isEmpty);

      en.onProgress!(_info('en', MultipartUploadState.completed,
          percentage: 100,
          videoUrl: 'https://cdn.example.com/input/102/en_trailer.mp4'));
      expect(p.movieVariantController('English', 'trailer').text,
          'https://cdn.example.com/input/102/en_trailer.mp4');
      expect(p.movieVariantController('Hindi', 'trailer').text,
          'https://cdn.example.com/input/101/hi_trailer.mp4');
    });

    test('teaser and trailer of the same language do not interfere', () {
      final p = VideoProvider()..setSelectedLanguages(['Hindi']);
      final trailer = _start(p, 'Hindi', 'trailer', '101');
      final teaser = _start(p, 'Hindi', 'teaser', '101');
      teaser.onProgress!(_info('t', MultipartUploadState.failed));
      expect(p.variantUploadError('Hindi', 'teaser'), isNotNull);
      expect(p.variantUploadError('Hindi', 'trailer'), isNull);
      trailer.onProgress!(_info('tr', MultipartUploadState.uploading, percentage: 70));
      expect(p.movieVariantUploadProgress('Hindi', 'trailer'), closeTo(.7, 1e-9));
      expect(p.isMovieVariantUploading('Hindi', 'teaser'), isFalse);
    });

    test('a failure updates only its own language', () {
      final p = VideoProvider()..setSelectedLanguages(['Hindi', 'English']);
      final hi = _start(p, 'Hindi', 'movie', '101');
      final en = _start(p, 'English', 'movie', '102');
      hi.onProgress!(_info('hi', MultipartUploadState.failed));
      en.onProgress!(_info('en', MultipartUploadState.uploading, percentage: 50));
      expect(p.variantUploadError('Hindi', 'movie'), isNotNull);
      expect(p.variantUploadError('English', 'movie'), isNull);
      expect(p.isMovieVariantUploading('English', 'movie'), isTrue);
    });

    test('a replaced upload of the same tile cannot write its stale URL', () {
      final p = VideoProvider()..setSelectedLanguages(['Hindi']);
      final first = _start(p, 'Hindi', 'trailer', '101');
      final second = _start(p, 'Hindi', 'trailer', '101');
      first.onProgress!(_info('1', MultipartUploadState.completed,
          videoUrl: 'https://cdn.example.com/old.mp4'));
      expect(p.movieVariantController('Hindi', 'trailer').text, isEmpty);
      second.onProgress!(_info('2', MultipartUploadState.completed,
          videoUrl: 'https://cdn.example.com/new.mp4'));
      expect(p.movieVariantController('Hindi', 'trailer').text,
          'https://cdn.example.com/new.mp4');
    });
  });

  group('Add Content: deletion is per language', () {
    test('deleting the Hindi trailer keeps the English trailer', () {
      final p = VideoProvider()..setSelectedLanguages(['Hindi', 'English']);
      p.movieVariantController('Hindi', 'trailer').text = 'hi.mp4';
      p.movieVariantController('English', 'trailer').text = 'en.mp4';
      p.trailerUrlController.text = 'hi.mp4';

      p.clearMovieVariant('Hindi', 'trailer');

      expect(p.movieVariantController('Hindi', 'trailer').text, isEmpty);
      expect(p.movieVariantController('English', 'trailer').text, 'en.mp4');
      // Shared summary controller follows the remaining language.
      expect(p.trailerUrlController.text, 'en.mp4');
    });

    test('deleting the Hindi poster keeps the English poster', () {
      final p = VideoProvider()..setSelectedLanguages(['Hindi', 'English']);
      p.movieVariantController('Hindi', 'poster1').text = 'hi.jpg';
      p.movieVariantController('English', 'poster1').text = 'en.jpg';
      p.clearMovieVariant('Hindi', 'poster1');
      expect(p.movieVariantController('English', 'poster1').text, 'en.jpg');
      expect(p.movieVariantController('Hindi', 'poster1').text, isEmpty);
    });
  });

  group('Edit Content: multi-language record', () {
    test('subtitles are mapped to their own language tiles', () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      expect(p.movieVariantController('Hindi', 'subtitle').text, _hiSub);
      expect(p.movieVariantController('English', 'subtitle').text, _enSub);
      expect(p.resolveEditedSubtitleList(), [_hiSub, _enSub]);
    });

    test('deleting the Hindi subtitle keeps the English subtitle', () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      p.clearMovieVariant('Hindi', 'subtitle');
      expect(p.movieVariantController('English', 'subtitle').text, _enSub);
      // Position kept so English stays mapped to English on reload.
      expect(p.resolveEditedSubtitleList(), ['', _enSub]);

      // Persistence: reopening the saved record maps it back correctly.
      final reopened = VideoProvider()
        ..setValu(_multiLanguageRecord()
          ..subtitleLanguageList = p.resolveEditedSubtitleList());
      expect(reopened.movieVariantController('Hindi', 'subtitle').text, isEmpty);
      expect(reopened.movieVariantController('English', 'subtitle').text, _enSub);
    });

    test('deleting the English subtitle keeps the Hindi subtitle', () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      p.clearMovieVariant('English', 'subtitle');
      expect(p.resolveEditedSubtitleList(), [_hiSub]);
    });

    test('subtitle-language selections (non-URL entries) are preserved', () {
      final record = _multiLanguageRecord()
        ..subtitleLanguageList = ['English', 'Hindi'];
      final p = VideoProvider()..setValu(record);
      expect(p.movieVariantController('Hindi', 'subtitle').text, isEmpty);
      expect(p.resolveEditedSubtitleList(), ['English', 'Hindi']);
    });

    test('deleting a record-level poster updates every tile and the payload',
        () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      expect(p.movieVariantController('English', 'poster1').text, _poster1);
      p.clearMovieVariant('Hindi', 'poster1');
      expect(p.movieVariantController('Hindi', 'poster1').text, isEmpty);
      expect(p.movieVariantController('English', 'poster1').text, isEmpty);
      expect(
          p.resolveEditedMediaUrl('poster1', _poster1, p.poster1Controller), '');
      // Trailer untouched.
      expect(p.resolveEditedMediaUrl('trailer', _trailer, p.trailerUrlController),
          _trailer);
    });

    test('a trailer uploaded on one tile is shown on every tile of the record',
        () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      final task = _start(p, 'English', 'trailer', '42');
      task.onProgress!(_info('x', MultipartUploadState.completed,
          videoUrl: 'https://cdn.example.com/input/42/new_trailer.mp4'));
      expect(p.movieVariantController('Hindi', 'trailer').text,
          'https://cdn.example.com/input/42/new_trailer.mp4');
      expect(
          p.resolveEditedMediaUrl('trailer', _trailer, p.trailerUrlController),
          'https://cdn.example.com/input/42/new_trailer.mp4');
    });
  });

  group('Edit Content video replacement', () {
    const newTrailer =
        'https://d3vbkzy3heipvb.cloudfront.net/output/trailer_new/trailer_new.m3u8';
    const newTeaser =
        'https://d3vbkzy3heipvb.cloudfront.net/output/teaser_new/teaser_new.m3u8';
    const newMovie =
        'https://d3vbkzy3heipvb.cloudfront.net/output/movie_new/movie_new.m3u8';

    test('replacing only the trailer registers the upload against the edited '
        'record and changes nothing else', () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      final task = _start(p, 'Hindi', 'trailer', '42');
      expect(task.contentId, '42');

      // Until completion the saved trailer is untouched.
      task.onProgress!(
          _info('t', MultipartUploadState.uploading, percentage: 50));
      expect(p.movieVariantController('Hindi', 'trailer').text, _trailer);

      task.onProgress!(_info('t', MultipartUploadState.completed,
          percentage: 100, videoUrl: newTrailer));
      expect(p.movieVariantController('Hindi', 'trailer').text, newTrailer);
      expect(p.variantUploadedFileName('Hindi', 'trailer'), 'Hindi_trailer.mp4');
      expect(
          p.resolveEditedMediaUrl('trailer', _trailer, p.trailerUrlController),
          newTrailer);
      expect(p.resolveEditedMediaUrl('teaser', '', p.teaserUrlController), '');
      expect(p.resolveEditedMediaUrl('movie', '', p.movieUrlController), '');
    });

    test('movie, trailer and teaser replaced in one session stay independent',
        () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      final trailer = _start(p, 'Hindi', 'trailer', '42');
      final teaser = _start(p, 'Hindi', 'teaser', '42');
      final movie = _start(p, 'Hindi', 'movie', '42');
      expect({identical(trailer, teaser), identical(teaser, movie)}, {false});

      teaser.onProgress!(_info('te', MultipartUploadState.completed,
          percentage: 100, videoUrl: newTeaser));
      movie.onProgress!(_info('m', MultipartUploadState.completed,
          percentage: 100, videoUrl: newMovie));
      trailer.onProgress!(_info('tr', MultipartUploadState.completed,
          percentage: 100, videoUrl: newTrailer));

      expect(
          p.resolveEditedMediaUrl('trailer', _trailer, p.trailerUrlController),
          newTrailer);
      expect(p.resolveEditedMediaUrl('teaser', '', p.teaserUrlController),
          newTeaser);
      expect(p.resolveEditedMediaUrl('movie', '', p.movieUrlController),
          newMovie);
    });

    test('a failed replacement keeps the saved trailer', () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      final task = _start(p, 'Hindi', 'trailer', '42');
      task.onProgress!(_info('t', MultipartUploadState.failed));
      expect(p.movieVariantController('Hindi', 'trailer').text, _trailer);
      expect(p.variantUploadedFileName('Hindi', 'trailer'), isNull);
      expect(
          p.resolveEditedMediaUrl('trailer', _trailer, p.trailerUrlController),
          _trailer);
    });

    test('cancelling a replacement keeps the saved trailer', () async {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      expect(await p.abortVariantUpload('Hindi', 'trailer'), isTrue);
      expect(p.movieVariantController('Hindi', 'trailer').text, _trailer);
      expect(
          p.resolveEditedMediaUrl('trailer', _trailer, p.trailerUrlController),
          _trailer);
    });

    test('Add Content cancel behaviour is unchanged (field cleared)', () async {
      final p = VideoProvider()..setSelectedLanguages(['Hindi']);
      p.movieVariantController('Hindi', 'trailer').text = newTrailer;
      expect(await p.abortVariantUpload('Hindi', 'trailer'), isTrue);
      expect(p.movieVariantController('Hindi', 'trailer').text, isEmpty);
    });
  });

  group('Content ID for uploads', () {
    testWidgets('Edit Content uploads use the edited record ID',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox));
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      expect(await p.resolveUploadContentId(context, 'Hindi'), '42');
      expect(await p.resolveUploadContentId(context, 'English'), '42');
    });

    testWidgets('Add Content reuses each language\'s own record ID (restored '
        'from a draft) and never a placeholder', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox));
      final p = VideoProvider();
      await p.loadFromDraft(MovieDraft(
        mediaHouseId: 1,
        formType: 'uploadMovie',
        title: 'Draft',
        contentType: 'MOVIE',
        languageVariants: {
          'Hindi': {'trailer': '', '_contentId': '501'},
          'English': {'trailer': '', '_contentId': '502'},
        },
      ));
      expect(p.isEditingExistingContent, isFalse);
      expect(p.variantContentIds, {'Hindi': 501, 'English': 502});
      expect(await p.resolveUploadContentId(context, 'Hindi'), '501');
      expect(await p.resolveUploadContentId(context, 'English'), '502');
      // The draft key is bookkeeping only, not a media field.
      expect(p.movieVariantControllers['Hindi']!.containsKey('_contentId'),
          isFalse);
    });

    testWidgets('new Add Content uploads create no content record',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox));
      final p = VideoProvider();
      // No title is needed and no record is created: the upload gets an
      // empty content ID and the record is created by the final Submit.
      expect(await p.resolveUploadContentId(context, 'Hindi'), '');
      expect(p.variantContentIds, isEmpty);
    });

    test('Initialize omits contentId when no content exists yet', () {
      for (final cid in ['', '  ', 'null', 'undefined', '0']) {
        expect(S3MultipartUploadTask.initiateContentId(cid), isNull,
            reason: 'cid="$cid"');
      }
      expect(S3MultipartUploadTask.initiateContentId(' 42 '), '42');
      expect(
          S3MultipartUploadTask.validateFile(_FakeVideoFile('trailer.mp4'), ''),
          isNull);
    });

    test('resetting the form forgets created IDs and edit mode', () {
      final p = VideoProvider()..setValu(_multiLanguageRecord());
      expect(p.isEditingExistingContent, isTrue);
      p.disposeData();
      expect(p.isEditingExistingContent, isFalse);
      expect(p.variantContentIds, isEmpty);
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
