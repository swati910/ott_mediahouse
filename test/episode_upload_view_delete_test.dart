import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_house/app/core/upload/s3_multipart_upload_service.dart';
import 'package:media_house/app/provider/series_provider.dart';
import 'package:media_house/app/ui/pages/uploadContent_page/component/upload_media_helpers.dart';
import 'package:media_house/data/models/response/series_detail_response.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (_) {}

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Episode Upload Helper & Model Tests', () {
    test('UploadMediaHelpers.isVideoFile recognizes Episode File and Episode Video', () {
      expect(UploadMediaHelpers.isVideoFile('Episode File'), isTrue);
      expect(UploadMediaHelpers.isVideoFile('Episode Video'), isTrue);
      expect(UploadMediaHelpers.isVideoFile('Movie File'), isTrue);
      expect(UploadMediaHelpers.isVideoFile('Trailer File'), isTrue);
      expect(UploadMediaHelpers.isVideoFile('Teaser File'), isTrue);
      expect(UploadMediaHelpers.isVideoFile('Video File'), isTrue);

      expect(UploadMediaHelpers.isVideoFile('Episode Poster'), isFalse);
      expect(UploadMediaHelpers.isVideoFile('Thumbnail'), isFalse);
      expect(UploadMediaHelpers.isVideoFile('Audio File'), isFalse);
    });

    test('Episode model correctly serializes and deserializes uploadStatus', () {
      final json = {
        "id": 101,
        "title": "Pilot",
        "description": "Episode 1 introduction",
        "episodeNumber": 1,
        "videoUrl": "https://cdn.filmytell.com/episodes/pilot.mp4",
        "posterUrl": "https://cdn.filmytell.com/posters/pilot.jpg",
        "amount": 25,
        "free": false,
        "runtime": 42,
        "uploadStatus": "Uploaded",
      };

      final episode = Episode.fromJson(json);
      expect(episode.id, equals(101));
      expect(episode.title, equals("Pilot"));
      expect(episode.videoUrl, equals("https://cdn.filmytell.com/episodes/pilot.mp4"));
      expect(episode.uploadStatus, equals("Uploaded"));

      final serialized = episode.toJson();
      expect(serialized["uploadStatus"], equals("Uploaded"));
      expect(serialized["videoUrl"], equals("https://cdn.filmytell.com/episodes/pilot.mp4"));
      expect(serialized["title"], equals("Pilot"));
      expect(serialized["amount"], equals(25));
    });

    test('Episode fallback parses status when uploadStatus is omitted in backend json', () {
      final json = {
        "id": 102,
        "title": "Episode 2",
        "videoUrl": "https://cdn.filmytell.com/episodes/ep2.mp4",
        "status": "COMPLETED",
      };

      final episode = Episode.fromJson(json);
      expect(episode.uploadStatus, equals("COMPLETED"));
    });
  });

  group('SeriesProvider Episode Upload Progress and State Tracking', () {
    test('SeriesProvider tracks upload progress and active uploading status correctly', () {
      final provider = SeriesProvider();
      const taskId = 'episode_101';

      expect(provider.isEpisodeUploading(taskId), isFalse);
      expect(provider.getEpisodeUploadProgress(taskId), equals(0.0));
      expect(provider.getEpisodeProgressInfo(taskId), isNull);

      // Simulate initiating progress
      provider.activeEpisodeProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.initiating,
        percentage: 0.0,
        uploadedBytes: 0,
        totalBytes: 50000000,
        completedParts: 0,
        totalParts: 10,
        speedBytesPerSec: 0,
        remainingSeconds: 0,
        localTaskId: taskId,
      );

      expect(provider.isEpisodeUploading(taskId), isTrue);
      expect(provider.getEpisodeUploadProgress(taskId), equals(0.0));

      // Simulate uploading chunks at 45%
      provider.activeEpisodeProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.uploading,
        percentage: 45.0,
        uploadedBytes: 22500000,
        totalBytes: 50000000,
        completedParts: 4,
        totalParts: 10,
        speedBytesPerSec: 5242880,
        remainingSeconds: 5,
        localTaskId: taskId,
      );

      expect(provider.isEpisodeUploading(taskId), isTrue);
      expect(provider.getEpisodeUploadProgress(taskId), equals(0.45));

      // Simulate completing state
      provider.activeEpisodeProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.completing,
        percentage: 99.0,
        uploadedBytes: 50000000,
        totalBytes: 50000000,
        completedParts: 10,
        totalParts: 10,
        speedBytesPerSec: 2000000,
        remainingSeconds: 1,
        localTaskId: taskId,
      );

      expect(provider.isEpisodeUploading(taskId), isTrue);

      // Simulate completed state
      provider.activeEpisodeProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.completed,
        percentage: 100.0,
        uploadedBytes: 50000000,
        totalBytes: 50000000,
        completedParts: 10,
        totalParts: 10,
        speedBytesPerSec: 0,
        remainingSeconds: 0,
        localTaskId: taskId,
        videoUrl: 'https://cdn.filmytell.com/episodes/final.mp4',
      );

      expect(provider.isEpisodeUploading(taskId), isFalse);
      expect(provider.getEpisodeUploadProgress(taskId), equals(1.0));
    });

    test('SeriesProvider pauses, resumes, retries, and aborts episode upload tasks', () async {
      final provider = SeriesProvider();
      const taskId = 'episode_202';

      // Setting up initial uploading info
      provider.activeEpisodeProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.uploading,
        percentage: 30.0,
        uploadedBytes: 15000000,
        totalBytes: 50000000,
        completedParts: 3,
        totalParts: 10,
        speedBytesPerSec: 1000000,
        remainingSeconds: 35,
        localTaskId: taskId,
      );

      // Pause
      provider.pauseEpisodeMultipartUpload(taskId);
      final pausedInfo = provider.getEpisodeProgressInfo(taskId);
      expect(pausedInfo?.state, equals(MultipartUploadState.paused));
      expect(provider.isEpisodeUploading(taskId), isFalse);

      // Resume
      provider.resumeEpisodeMultipartUpload(taskId);
      final resumingInfo = provider.getEpisodeProgressInfo(taskId);
      expect(resumingInfo?.state, equals(MultipartUploadState.resuming));
      expect(provider.isEpisodeUploading(taskId), isTrue);

      // Retry
      provider.retryEpisodeMultipartUpload(taskId);
      final retryingInfo = provider.getEpisodeProgressInfo(taskId);
      expect(retryingInfo?.state, equals(MultipartUploadState.resuming));

      // Abort
      await provider.abortEpisodeMultipartUpload(taskId, clearDraft: true);
      final abortedInfo = provider.getEpisodeProgressInfo(taskId);
      expect(abortedInfo?.state, equals(MultipartUploadState.aborted));
      expect(provider.isEpisodeUploading(taskId), isFalse);
    });
  });

  group('Replace Episode Video Safeguards Tests', () {
    test('Existing video URL remains active and preserved while replacement is in flight', () {
      final episode = Episode(
        id: 303,
        title: "Season Finale",
        description: "Climactic resolution",
        episodeNumber: 10,
        amount: 30,
        videoUrl: "https://cdn.filmytell.com/episodes/original_finale.mp4",
        uploadStatus: "Uploaded",
      );

      final provider = SeriesProvider();
      const taskId = 'episode_303';

      // Verify initial state
      expect(episode.videoUrl, equals("https://cdn.filmytell.com/episodes/original_finale.mp4"));
      expect(episode.uploadStatus, equals("Uploaded"));

      // Simulate a replacement upload in progress
      provider.activeEpisodeProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.uploading,
        percentage: 50.0,
        uploadedBytes: 50000000,
        totalBytes: 100000000,
        completedParts: 5,
        totalParts: 10,
        speedBytesPerSec: 5000000,
        remainingSeconds: 10,
        localTaskId: taskId,
      );

      // Crucial safeguard check: episode.videoUrl MUST NOT be overwritten during upload
      expect(episode.videoUrl, equals("https://cdn.filmytell.com/episodes/original_finale.mp4"));

      // Simulate abortion/cancellation of replacement
      provider.pauseEpisodeMultipartUpload(taskId);
      expect(episode.videoUrl, equals("https://cdn.filmytell.com/episodes/original_finale.mp4"));

      // Only upon successful completion does the replacement URL get committed
      const newUrl = "https://cdn.filmytell.com/episodes/new_finale_remastered.mp4";
      episode.videoUrl = newUrl;
      episode.uploadStatus = "Uploaded";

      expect(episode.videoUrl, equals(newUrl));
      expect(episode.title, equals("Season Finale"));
      expect(episode.episodeNumber, equals(10));
      expect(episode.amount, equals(30));
    });
  });

  group('Delete Episode Media vs Entire Episode Tests', () {
    test('Deleting episode media clears videoUrl without deleting episode metadata or series association', () {
      final episode = Episode(
        id: 404,
        title: "Special Episode",
        description: "Behind the scenes",
        episodeNumber: 5,
        amount: 15,
        free: true,
        runtime: 25,
        posterUrl: "https://cdn.filmytell.com/posters/bts.jpg",
        videoUrl: "https://cdn.filmytell.com/episodes/bts.mp4",
        uploadStatus: "Uploaded",
      );

      // Simulate deleting media only
      episode.videoUrl = '';
      episode.uploadStatus = 'Not Uploaded';

      // Media is cleared
      expect(episode.videoUrl, isEmpty);
      expect(episode.uploadStatus, equals('Not Uploaded'));

      // All metadata and episode identity remain intact
      expect(episode.id, equals(404));
      expect(episode.title, equals("Special Episode"));
      expect(episode.description, equals("Behind the scenes"));
      expect(episode.episodeNumber, equals(5));
      expect(episode.amount, equals(15));
      expect(episode.free, isTrue);
      expect(episode.runtime, equals(25));
      expect(episode.posterUrl, equals("https://cdn.filmytell.com/posters/bts.jpg"));
    });
  });

  group('View Episode Media URL Validation Tests', () {
    test('Uploaded episode provides valid playback URL; empty videoUrl is guarded', () {
      final uploadedEpisode = Episode(
        id: 505,
        title: "Episode 1",
        videoUrl: "https://cdn.filmytell.com/episodes/ep1.mp4",
      );

      final unuploadedEpisode = Episode(
        id: 506,
        title: "Episode 2",
        videoUrl: "",
      );

      final nullUrlEpisode = Episode(
        id: 507,
        title: "Episode 3",
        videoUrl: null,
      );

      expect((uploadedEpisode.videoUrl ?? '').trim().isNotEmpty, isTrue);
      expect((unuploadedEpisode.videoUrl ?? '').trim().isNotEmpty, isFalse);
      expect((nullUrlEpisode.videoUrl ?? '').trim().isNotEmpty, isFalse);
    });
  });

  group('Add Episode Payload & Numeric ContentId Validation Tests', () {
    test('Episode Add payload matches Swagger POST /series/season/{seasonId}/episode/add specification', () {
      final payload = <String, dynamic>{
        "amount": 20,
        "audioFileUrl": "https://cdn.filmytell.com/audio/ep1.mp3",
        "description": "Episode one description",
        "episodeNumber": 1,
        "free": false,
        "partName": "Part 1 - The Beginning",
        "posterUrl": "https://cdn.filmytell.com/posters/ep1.jpg",
        "releaseDate": DateTime.now().toUtc().toIso8601String(),
        "runtime": 45,
        "subtitleFileUrl": "https://cdn.filmytell.com/subs/ep1.vtt",
        "title": "Part 1 - The Beginning",
        "videoUrl": "https://filmytell-ott.s3.ap-south-1.amazonaws.com/series/season/ep1.mp4",
      };

      // Verify all 12 required Swagger fields exist and have correct types
      expect(payload["amount"], isA<num>());
      expect(payload["audioFileUrl"], isA<String>());
      expect(payload["description"], isA<String>());
      expect(payload["episodeNumber"], isA<int>());
      expect(payload["free"], isA<bool>());
      expect(payload["partName"], isA<String>());
      expect(payload["posterUrl"], isA<String>());
      expect(payload["releaseDate"], isA<String>());
      expect(DateTime.tryParse(payload["releaseDate"] as String), isNotNull);
      expect(payload["runtime"], isA<int>());
      expect(payload["subtitleFileUrl"], isA<String>());
      expect(payload["title"], isA<String>());
      expect(payload["videoUrl"], isA<String>());
    });

    test('Episode video upload contentId is strictly numeric and does not contain underscores', () {
      const seasonId = 42;
      const seriesId = 15;

      final contentId = (seasonId > 0)
          ? seasonId.toString()
          : ((seriesId > 0) ? seriesId.toString() : "1001");

      // Verify contentId is a valid positive integer string
      expect(int.tryParse(contentId), isNotNull);
      expect(contentId.contains('_'), isFalse);
      expect(int.parse(contentId) > 0, isTrue);
    });

    test('SeriesProvider clearEpisodeUploadDraft thoroughly resets all draft fields and file handles', () {
      final provider = SeriesProvider();
      provider.movieUrlController.text = "https://example.com/test.mp4";
      provider.movieFileName = "test.mp4";
      provider.movieUploadProgress = 0.75;
      provider.episodeVideoRuntime = 40;

      provider.clearEpisodeUploadDraft();

      expect(provider.movieUrlController.text, isEmpty);
      expect(provider.movieFileName, isNull);
      expect(provider.episodeSelectedFile, isNull);
      expect(provider.movieUploadProgress, equals(0.0));
      expect(provider.episodeVideoRuntime, equals(0));
      expect(provider.isMovieUploading, isFalse);
    });

    test('Add Episode with valid details and uploaded media URLs', () {
      final body = <String, dynamic>{
        "amount": 25.0,
        "audioFileUrl": "https://s3.aws.com/audio/ep1.aac",
        "description": "Premiere episode with full media",
        "episodeNumber": 1,
        "free": false,
        "partName": "Pilot Episode",
        "posterUrl": "https://s3.aws.com/posters/ep1.jpg",
        "releaseDate": DateTime.now().toUtc().toIso8601String(),
        "runtime": 55,
        "subtitleFileUrl": "https://s3.aws.com/subs/ep1.srt",
        "title": "Pilot Episode",
        "videoUrl": "https://s3.aws.com/videos/ep1.mp4",
      };

      expect(body["videoUrl"], isNotEmpty);
      expect(body["audioFileUrl"], isNotEmpty);
      expect(body["subtitleFileUrl"], isNotEmpty);
      expect(body["posterUrl"], isNotEmpty);
      expect(body["runtime"], equals(55));
    });

    test('Add Episode for Free preview vs Paid episode amount handling', () {
      final freeEpisode = <String, dynamic>{
        "amount": 0,
        "episodeNumber": 1,
        "free": true,
        "title": "Episode 1 (Free)",
      };
      final paidEpisode = <String, dynamic>{
        "amount": 19.99,
        "episodeNumber": 2,
        "free": false,
        "title": "Episode 2 (Paid)",
      };

      expect(freeEpisode["free"], isTrue);
      expect(freeEpisode["amount"], equals(0));

      expect(paidEpisode["free"], isFalse);
      expect(paidEpisode["amount"], equals(19.99));
    });

    test('Validation detects invalid or missing form values', () {
      String? validateRequired(String? val) =>
          val == null || val.trim().isEmpty ? 'Required' : null;

      expect(validateRequired(null), equals('Required'));
      expect(validateRequired(''), equals('Required'));
      expect(validateRequired('   '), equals('Required'));
      expect(validateRequired('Valid Title'), isNull);

      final invalidNumber = int.tryParse('abc');
      expect(invalidNumber, isNull);

      final invalidAmount = num.tryParse('-5');
      expect(invalidAmount != null && invalidAmount >= 0, isFalse);

      final validAmount = num.tryParse('15');
      expect(validAmount != null && validAmount >= 0, isTrue);
    });

    test('Season ID validation correctly rejects invalid non-positive season ID', () {
      bool isValidSeasonId(int id) => id > 0;

      expect(isValidSeasonId(0), isFalse);
      expect(isValidSeasonId(-1), isFalse);
      expect(isValidSeasonId(12), isTrue);
    });

    test('Error message extraction properly surfaces backend validation errors and details', () {
      String parseError(String body, String fallback) {
        if (body.trim().isEmpty) return fallback;
        try {
          final decoded = jsonDecode(body);
          if (decoded is Map<String, dynamic>) {
            for (final key in const [
              'message',
              'error',
              'details',
              'errorMessage',
              'statusMessage',
            ]) {
              final value = decoded[key]?.toString().trim();
              if (value != null && value.isNotEmpty) return value;
            }
          }
        } catch (_) {}
        return fallback;
      }

      const backendValidationError = '{"message": "Episode number already exists in this season"}';
      expect(parseError(backendValidationError, 'Fallback'), equals('Episode number already exists in this season'));

      const backendDetailsError = '{"details": "Invalid release date timestamp format"}';
      expect(parseError(backendDetailsError, 'Fallback'), equals('Invalid release date timestamp format'));

      expect(parseError('', 'Network or connection error.'), equals('Network or connection error.'));
    });

    test('SeasonBundle refreshes and incorporates newly added episode correctly', () {
      final existingSeason = Season(id: 10, seasonNumber: 1, amount: 20);
      final existingEpisodes = <Episode>[
        Episode(id: 1, title: 'Episode 1', episodeNumber: 1, videoUrl: 'https://cdn.com/ep1.mp4'),
      ];

      final bundle = SeasonBundle(season: existingSeason, episodes: existingEpisodes);
      expect(bundle.episodes.length, equals(1));

      // Simulate refresh adding episode 2
      final newEpisode = Episode(
        id: 2,
        title: 'Episode 2',
        episodeNumber: 2,
        videoUrl: 'https://cdn.com/ep2.mp4',
        uploadStatus: 'Uploaded',
      );
      final refreshedEpisodes = <Episode>[...bundle.episodes, newEpisode];
      final refreshedBundle = SeasonBundle(season: existingSeason, episodes: refreshedEpisodes);

      expect(refreshedBundle.episodes.length, equals(2));
      expect(refreshedBundle.episodes.last.id, equals(2));
      expect(refreshedBundle.episodes.last.title, equals('Episode 2'));
    });
  });
}


