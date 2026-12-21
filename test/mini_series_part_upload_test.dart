import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/upload/s3_multipart_upload_service.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_html/html.dart' as html;

class _FakeVideoFile implements html.File {
  _FakeVideoFile(this.name, {this.size = 1});
  @override
  final String name;
  @override
  final int size;
  @override
  String get type => 'video/mp4';
  @override
  int get lastModified => 0;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MultipartProgressInfo _info(MultipartUploadState state,
        {double percentage = 0, String videoUrl = ''}) =>
    MultipartProgressInfo(
      state: state,
      percentage: percentage,
      uploadedBytes: 0,
      totalBytes: 100,
      completedParts: 0,
      totalParts: 1,
      speedBytesPerSec: 0,
      remainingSeconds: 0,
      localTaskId: 'test',
      videoUrl: videoUrl,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Starts a part upload without awaiting the network part (it fails in
  /// tests); returns the task so its progress can be driven by hand.
  S3MultipartUploadTask start(ShortProvider p, String taskId, html.File file,
      Map<String, String> urls) {
    p
        .startPartMultipartUpload(
          file: file,
          contentId: '1',
          taskId: taskId,
          onCompleted: (url) => urls[taskId] = url,
        )
        .catchError((_) {});
    return p.partUploadTask(taskId)!;
  }

  test('seven episodes upload independently and each gets its own URL', () {
    final p = ShortProvider();
    final urls = <String, String>{};
    final tasks = {
      for (var n = 1; n <= 7; n++)
        'short_1_part_$n': start(p, 'short_1_part_$n',
            _FakeVideoFile('episode_$n.mp4'), urls),
    };
    // Every episode has its own upload task and file.
    expect(tasks.values.toSet().length, 7);
    for (var n = 1; n <= 7; n++) {
      expect(p.partUploadFile('short_1_part_$n')!.name, 'episode_$n.mp4');
    }

    // Episodes progress independently.
    tasks['short_1_part_2']!.onProgress!(
        _info(MultipartUploadState.uploading, percentage: 65));
    tasks['short_1_part_1']!.onProgress!(
        _info(MultipartUploadState.uploading, percentage: 100));
    expect(p.getPartProgressInfo('short_1_part_2')!.percentage, 65);
    expect(p.getPartProgressInfo('short_1_part_1')!.percentage, 100);
    expect(p.isPartUploadActive('short_1_part_2'), isTrue);

    // Completion (in any order) maps each final URL to its own episode.
    for (final n in [3, 7, 1, 5, 2, 6, 4]) {
      tasks['short_1_part_$n']!.onProgress!(_info(
          MultipartUploadState.completed,
          percentage: 100,
          videoUrl: 'https://cdn/output/ep$n/ep$n.m3u8'));
    }
    for (var n = 1; n <= 7; n++) {
      expect(urls['short_1_part_$n'], 'https://cdn/output/ep$n/ep$n.m3u8');
      expect(p.isPartUploadPending('short_1_part_$n'), isFalse);
    }
  });

  test('no URL is reported before multipart completion, and only once', () {
    final p = ShortProvider();
    final urls = <String, String>{};
    final calls = <String>[];
    final task = start(p, 't1', _FakeVideoFile('a.mp4'), urls);
    p.startPartMultipartUpload(
            file: _FakeVideoFile('b.mp4'),
            contentId: '1',
            taskId: 't2',
            onCompleted: calls.add)
        .catchError((_) {});

    task.onProgress!(_info(MultipartUploadState.uploading, percentage: 99));
    task.onProgress!(_info(MultipartUploadState.completing, percentage: 99));
    expect(urls, isEmpty);
    // Completed without a URL is not a success.
    task.onProgress!(_info(MultipartUploadState.completed, percentage: 100));
    expect(urls, isEmpty);
    task.onProgress!(_info(MultipartUploadState.completed,
        percentage: 100, videoUrl: 'https://cdn/a.m3u8'));
    task.onProgress!(_info(MultipartUploadState.completed,
        percentage: 100, videoUrl: 'https://cdn/a.m3u8'));
    expect(urls, {'t1': 'https://cdn/a.m3u8'});
    expect(calls, isEmpty); // the other episode is untouched
  });

  test('a failed upload stays pending (retryable) and keeps its own file', () {
    final p = ShortProvider();
    final task = start(p, 'ep1', _FakeVideoFile('ep1.mp4'), {});
    start(p, 'ep2', _FakeVideoFile('ep2.mp4'), {});
    task.onProgress!(_info(MultipartUploadState.failed));
    expect(p.isPartUploadPending('ep1'), isTrue);
    expect(p.isPartUploadActive('ep1'), isFalse);
    // Retry/resume of ep1 uses ep1's file, never another episode's.
    expect(p.partUploadFile('ep1')!.name, 'ep1.mp4');
    expect(p.partUploadFile('ep2')!.name, 'ep2.mp4');
  });

  test('an invalid video is rejected by the existing validation, no upload',
      () async {
    final p = ShortProvider();
    await p.startPartMultipartUpload(
      file: _FakeVideoFile('notes.pdf'),
      contentId: '1',
      taskId: 'bad',
    );
    expect(p.partUploadTask('bad'), isNull);
    final info = p.getPartProgressInfo('bad')!;
    expect(info.state, MultipartUploadState.failed);
    expect(info.errorMessage, contains('Unsupported video extension'));

    await p.startPartMultipartUpload(
      file: _FakeVideoFile('empty.mp4', size: 0),
      contentId: '1',
      taskId: 'empty',
    );
    expect(p.getPartProgressInfo('empty')!.errorMessage, contains('empty'));
  });
}
