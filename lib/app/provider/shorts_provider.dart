import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:media_house/app/core/constant/api_constant.dart';
import 'package:media_house/data/models/shorts.dart';
import 'package:media_house/data/models/response/language_group_response.dart';
import 'package:universal_html/html.dart' as html;

import '../../data/models/response/short_detail_response.dart';
import '../../data/models/response/video_upload_response.dart';
import '../core/auth/auth_service.dart';
import '../core/network/api_helper.dart';
import '../core/utils/sharepreferences.dart';
import '../core/upload/multipart_upload_persistence.dart';
import '../core/upload/s3_multipart_upload_service.dart';
import '../widget/show_toast.dart';
import 'videoProvider.dart';

enum PartVideoUploadStatus { success, failure, cancelled }

/// Outcome of a Mini-Series part video upload, returned to the calling UI so
/// it can confirm success or show why the upload failed (the provider has no
/// screen context of its own).
class PartVideoUploadResult {
  final PartVideoUploadStatus status;
  final String? url;
  final String? errorMessage;

  /// Video duration in seconds reported by the upload API, when present.
  final int? durationSec;

  const PartVideoUploadResult.success(String this.url, {this.durationSec})
      : status = PartVideoUploadStatus.success,
        errorMessage = null;
  const PartVideoUploadResult.failure(String this.errorMessage)
      : status = PartVideoUploadStatus.failure,
        url = null,
        durationSec = null;
  const PartVideoUploadResult.cancelled()
      : status = PartVideoUploadStatus.cancelled,
        url = null,
        errorMessage = null,
        durationSec = null;

  bool get isSuccess => status == PartVideoUploadStatus.success;
  bool get isFailure => status == PartVideoUploadStatus.failure;
  bool get isCancelled => status == PartVideoUploadStatus.cancelled;
}

class ShortProvider extends ChangeNotifier {
  List<ShortModel> shorts = [];
  ShortDetailResponse? shortDetail;
  bool isLoading = false;
  String? shortsError;
  int shortsTotalItems = 0;
  int shortsTotalPages = 0;
  int shortsCurrentPage = 0;
  int _shortsRequestSerial = 0;
  bool _isUploading = false;
  bool _isMovieUploading = false;
  double movieUploadProgress = 0.0;
  Map<String, List<String>> _groupedLanguageOptions = {};
  Future<void>? _languageOptionsRequest;
  Map<String, List<String>> get groupedLanguageOptions =>
      Map.unmodifiable(_groupedLanguageOptions);
  List<String> get languageOptions => _groupedLanguageOptions.values
      .expand((items) => items)
      .where((item) => item.trim().isNotEmpty)
      .toSet()
      .toList();
  bool _isLanguageOptionsLoading = false;
  bool get isLanguageOptionsLoading => _isLanguageOptionsLoading;
  String? _languageOptionsError;
  String? get languageOptionsError => _languageOptionsError;
  bool get isMovieUploading => _isMovieUploading;

  final TextEditingController movieUrlController = TextEditingController();

  html.File? partSelectedFile;
  final Map<String, S3MultipartUploadTask> _partUploadTasks = {};
  final Map<String, MultipartProgressInfo> _partUploadProgressInfo = {};

  /// The file of each part upload (by task id), so pause/resume/retry of one
  /// episode can never pick up another episode's file.
  final Map<String, html.File> _partSelectedFiles = {};

  /// Completion callback of each part upload (by task id). It also fires when
  /// a failed upload later completes through Retry/Resume.
  final Map<String, void Function(String url)> _partCompletionCallbacks = {};
  final Set<String> _partCompletionNotified = {};

  MultipartProgressInfo? getPartProgressInfo(String taskId) =>
      _partUploadProgressInfo[taskId];

  @visibleForTesting
  S3MultipartUploadTask? partUploadTask(String taskId) =>
      _partUploadTasks[taskId];

  @visibleForTesting
  html.File? partUploadFile(String taskId) => _partSelectedFiles[taskId];

  /// True while the part upload [taskId] is running (not finished, failed,
  /// paused or cancelled).
  bool isPartUploadActive(String taskId) {
    final state = _partUploadProgressInfo[taskId]?.state;
    return state == MultipartUploadState.initiating ||
        state == MultipartUploadState.uploading ||
        state == MultipartUploadState.completing ||
        state == MultipartUploadState.resuming ||
        state == MultipartUploadState.aborting;
  }

  /// True while the upload [taskId] exists and has not completed: running,
  /// paused or failed (retryable).
  bool isPartUploadPending(String taskId) {
    final state = _partUploadProgressInfo[taskId]?.state;
    return state != null &&
        state != MultipartUploadState.completed &&
        state != MultipartUploadState.aborted &&
        state != MultipartUploadState.idle;
  }

  /// Uploads one Mini Series part video with the same S3 multipart upload as
  /// Add Content (initiate -> presigned chunk PUTs with ETags and retries ->
  /// complete). Every [taskId] is an independent upload with its own session,
  /// parts, ETags and progress. [onCompleted] receives the final playback URL
  /// returned by the complete API — only after the upload has completed.
  Future<void> startPartMultipartUpload({
    required html.File file,
    required String contentId,
    required String taskId,
    void Function(String url)? onCompleted,
  }) async {
    final validationError = S3MultipartUploadTask.validateFile(file, contentId);
    if (validationError != null) {
      _partUploadProgressInfo[taskId] = MultipartProgressInfo(
        state: MultipartUploadState.failed,
        percentage: 0,
        uploadedBytes: 0,
        totalBytes: file.size,
        completedParts: 0,
        totalParts: 0,
        speedBytesPerSec: 0,
        remainingSeconds: 0,
        localTaskId: taskId,
        errorMessage: validationError,
      );
      notifyListeners();
      return;
    }

    _partSelectedFiles[taskId] = file;
    _partCompletionNotified.remove(taskId);
    if (onCompleted != null) {
      _partCompletionCallbacks[taskId] = onCompleted;
    }

    late final S3MultipartUploadTask task;
    task = S3MultipartUploadTask(
      localTaskId: taskId,
      file: file,
      contentId: contentId,
      onProgress: (info) {
        _partUploadProgressInfo[taskId] = info;
        if (info.state == MultipartUploadState.completed &&
            !_partCompletionNotified.contains(taskId)) {
          // Same rule as Add Content: the complete API's playback URL only.
          final url = task.videoUrl.isNotEmpty ? task.videoUrl : info.videoUrl;
          if (url.isNotEmpty) {
            _partCompletionNotified.add(taskId);
            _partCompletionCallbacks[taskId]?.call(url);
          }
        }
        notifyListeners();
      },
    );

    _partUploadTasks[taskId] = task;
    notifyListeners();
    await task.startOrResume();
  }

  void pausePartMultipartUpload(String taskId) {
    _partUploadTasks[taskId]?.pause();
  }

  Future<void> resumePartMultipartUpload(String taskId,
      {html.File? file}) async {
    final task = _partUploadTasks[taskId];
    final targetFile = file ?? _partSelectedFiles[taskId];
    if (task != null && targetFile != null) {
      await task.startOrResume(reselectedFile: targetFile);
    }
  }

  Future<void> retryPartMultipartUpload(String taskId) async {
    final task = _partUploadTasks[taskId];
    final targetFile = _partSelectedFiles[taskId];
    if (task != null && targetFile != null) {
      await task.startOrResume(reselectedFile: targetFile);
    }
  }

  Future<bool> abortPartMultipartUpload(String taskId,
      {BuildContext? context}) async {
    final task = _partUploadTasks[taskId];
    final success = (await task?.abort()) ?? true;
    if (success) {
      _partUploadTasks.remove(taskId);
      _partUploadProgressInfo.remove(taskId);
      _partSelectedFiles.remove(taskId);
      _partCompletionCallbacks.remove(taskId);
      _partCompletionNotified.remove(taskId);
      notifyListeners();
      if (context != null && context.mounted) {
        CustomToast.show(context, "Upload cancelled successfully.",
            isSuccess: true);
      }
    } else {
      notifyListeners();
      if (context != null && context.mounted) {
        CustomToast.show(
            context, "Unable to cancel the upload. Please try again.",
            isSuccess: false);
      }
    }
    return success;
  }

  /// Duration in whole seconds read from the video file's metadata in the
  /// browser (the multipart complete API does not return it), as the series
  /// episode upload does. Null when it cannot be read.
  static Future<int?> readVideoDurationSeconds(html.File file) async {
    try {
      final blobUrl = html.Url.createObjectUrl(file);
      final video = html.VideoElement()
        ..preload = 'metadata'
        ..src = blobUrl;
      try {
        await video.onLoadedMetadata.first.timeout(const Duration(seconds: 15));
        final seconds = video.duration.round();
        return seconds > 0 ? seconds : null;
      } finally {
        html.Url.revokeObjectUrl(blobUrl);
      }
    } catch (_) {
      return null;
    }
  }

  /// Message of the last failed part-video upload, or null. Shown inline by
  /// the part dialog next to a Retry action; cleared when a new upload starts.
  String? _videoUploadError;
  String? get videoUploadError => _videoUploadError;

  /// File of the last failed upload, kept so the user can retry it without
  /// picking it again.
  html.File? _retryWebVideo;
  XFile? _retryMobileVideo;
  bool get canRetryVideoUpload =>
      _retryWebVideo != null || _retryMobileVideo != null;

  void clearVideoUploadError() {
    if (_videoUploadError == null &&
        _retryWebVideo == null &&
        _retryMobileVideo == null) {
      return;
    }
    _videoUploadError = null;
    _retryWebVideo = null;
    _retryMobileVideo = null;
    notifyListeners();
  }

  void _beginVideoUpload() {
    _videoUploadError = null;
    movieUploadProgress = 0.0;
    _isMovieUploading = true;
    _isUploading = true;
    notifyListeners();
  }

  /// Ends an upload. On success the new URL becomes the part's video; on
  /// failure the previous URL in [movieUrlController] is left untouched.
  PartVideoUploadResult _finishVideoUpload(PartVideoUploadResult result) {
    _isMovieUploading = false;
    _isUploading = false;
    if (result.isSuccess) {
      movieUrlController.text = result.url!;
      movieUploadProgress = 1.0;
      _videoUploadError = null;
      _retryWebVideo = null;
      _retryMobileVideo = null;
    } else if (result.isFailure) {
      movieUploadProgress = 0.0;
      _videoUploadError = result.errorMessage;
      debugPrint('[ShortVideoUpload] failed: ${result.errorMessage}');
    } else {
      movieUploadProgress = 0.0;
    }
    notifyListeners();
    return result;
  }

  /// Reads the video URL from an upload response, or describes why it can't.
  @visibleForTesting
  PartVideoUploadResult resultFromUploadResponse(int? status, String? body) {
    if (!_isVideoUploadSuccessStatus(status)) {
      return PartVideoUploadResult.failure(_uploadErrorMessage(status, body));
    }
    try {
      final decoded = json.decode(body ?? '');
      final data = VideoUploadResponse.fromJson(decoded).data;
      final url = data?.fullUrl?.trim();
      if (url == null || url.isEmpty) {
        return const PartVideoUploadResult.failure(
            'The server did not return a video URL. Please try again.');
      }
      final duration = data?.duration;
      return PartVideoUploadResult.success(url,
          durationSec: (duration != null && duration > 0) ? duration : null);
    } catch (_) {
      return const PartVideoUploadResult.failure(
          'The server returned an unexpected response. Please try again.');
    }
  }

  static String _uploadErrorMessage(int? status, String? body) {
    try {
      final decoded = json.decode(body ?? '');
      if (decoded is Map) {
        for (final key in const ['message', 'error', 'details']) {
          final value = decoded[key]?.toString().trim();
          if (value != null && value.isNotEmpty) return value;
        }
      }
    } catch (_) {}
    return status == null || status == 0
        ? 'Network error while uploading the video. Check your connection and try again.'
        : 'Video upload failed ($status). Please try again.';
  }

  /// Opens the web file picker and uploads the chosen video. Completes when
  /// the upload finishes (or the picker is cancelled).
  Future<PartVideoUploadResult> uploadVideoWeb(bool isTrailer) {
    final completer = Completer<PartVideoUploadResult>();
    final uploadInput = html.FileUploadInputElement()..accept = 'video/*';

    uploadInput.onChange.first.then((_) async {
      final file = uploadInput.files?.first;
      if (completer.isCompleted) return;
      if (file == null) {
        completer.complete(const PartVideoUploadResult.cancelled());
        return;
      }
      completer.complete(await _uploadWebVideoFile(file));
    });
    // Browsers that support it fire `cancel` when the picker is dismissed.
    uploadInput.on['cancel'].first.then((_) {
      if (!completer.isCompleted) {
        completer.complete(const PartVideoUploadResult.cancelled());
      }
    });
    uploadInput.click();
    return completer.future;
  }

  Future<PartVideoUploadResult> _uploadWebVideoFile(html.File file) async {
    partSelectedFile = file;
    _retryWebVideo = file;
    _retryMobileVideo = null;
    _beginVideoUpload();

    final completer = Completer<PartVideoUploadResult>();
    void finish(PartVideoUploadResult result) {
      if (!completer.isCompleted) {
        completer.complete(_finishVideoUpload(result));
      }
    }

    try {
      final xhr = html.HttpRequest();
      final formData = html.FormData()..appendBlob('file', file, file.name);

      xhr.upload.onProgress.listen((e) {
        if (e.lengthComputable == true &&
            e.loaded != null &&
            e.total != null &&
            e.total! > 0) {
          movieUploadProgress = e.loaded! / e.total!;
          notifyListeners();
        }
      });
      xhr.onLoad.listen((_) =>
          finish(resultFromUploadResponse(xhr.status, xhr.responseText)));
      xhr.onError.listen((_) => finish(PartVideoUploadResult.failure(
          _uploadErrorMessage(xhr.status, xhr.responseText))));
      xhr.onAbort.listen((_) => finish(const PartVideoUploadResult.failure(
          'The video upload was interrupted. Please try again.')));

      xhr.open('POST', ApiConstant.uploadVideoMetadata);
      final headers = await AuthService.authHeaders(includeJson: false);
      headers.forEach(xhr.setRequestHeader);
      xhr.send(formData);
    } catch (e) {
      finish(PartVideoUploadResult.failure(
          'Unable to start the video upload. Please try again.'));
      debugPrint('[ShortVideoUpload] start error: $e');
    }
    return completer.future;
  }

  /// Picks and uploads a part video. The returned result tells the caller
  /// whether it succeeded (with the new URL), failed (with a message for the
  /// user; the previous video is kept) or was cancelled.
  Future<PartVideoUploadResult> uploadVideo(bool isTrailer) async {
    // The uploading state is only entered once a file has been chosen, so a
    // cancelled picker never leaves the card stuck in "uploading".
    if (kIsWeb) {
      return uploadVideoWeb(isTrailer);
    }
    final XFile? pickedFile;
    try {
      pickedFile = await ImagePicker().pickVideo(source: ImageSource.gallery);
    } catch (e) {
      return _finishVideoUpload(PartVideoUploadResult.failure(
          'Unable to open the video picker. Please try again.'));
    }
    if (pickedFile == null) {
      return const PartVideoUploadResult.cancelled();
    }
    return _uploadMobileVideo(pickedFile, isTrailer);
  }

  /// Uploads the last failed video again without picking it again.
  Future<PartVideoUploadResult> retryVideoUpload() async {
    final web = _retryWebVideo;
    if (kIsWeb && web != null) return _uploadWebVideoFile(web);
    final mobile = _retryMobileVideo;
    if (!kIsWeb && mobile != null) return _uploadMobileVideo(mobile, false);
    return const PartVideoUploadResult.failure(
        'Please select the video file again.');
  }

  /// Uploads an already-picked (non-web) video file.
  @visibleForTesting
  Future<PartVideoUploadResult> uploadPickedVideo(XFile pickedFile) =>
      _uploadMobileVideo(pickedFile, false);

  Future<PartVideoUploadResult> _uploadMobileVideo(
      XFile pickedFile, bool isTrailer) async {
    _retryMobileVideo = pickedFile;
    _retryWebVideo = null;
    _beginVideoUpload();
    try {
      final file = io.File(pickedFile.path);
      final totalBytes = await file.length();
      debugPrint(
          "Starting upload for ${isTrailer ? 'trailer' : 'movie'}, file size: $totalBytes bytes");

      int bytesSent = 0;
      final progressStream = file.openRead().transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (data, sink) {
            bytesSent += data.length;
            if (totalBytes > 0) {
              movieUploadProgress = bytesSent / totalBytes;
              notifyListeners();
            }
            sink.add(data);
          },
        ),
      );

      final request = http.MultipartRequest(
          'POST', Uri.parse(ApiConstant.uploadVideoMetadata));
      request.headers.addAll(
        await AuthService.authHeaders(includeJson: false),
      );
      request.files.add(http.MultipartFile(
        'file',
        progressStream,
        totalBytes,
        filename: pickedFile.name,
      ));

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();
      return _finishVideoUpload(
          resultFromUploadResponse(response.statusCode, responseBody));
    } catch (e) {
      debugPrint('[ShortVideoUpload] error: $e');
      return _finishVideoUpload(
          PartVideoUploadResult.failure(_uploadErrorMessage(null, null)));
    }
  }

  bool _isVideoUploadSuccessStatus(int? statusCode) {
    return statusCode == 200 || statusCode == 201 || statusCode == 202;
  }

  Future<void> fetchShorts({
    String keyword = '',
    int page = 0,
    int size = 10,
  }) async {
    final localSharePreferences = LocalSharePreferences();
    final mediaHouse = await localSharePreferences.getMediaHouse();
    final mediaHouseId = mediaHouse?.id;
    if (mediaHouseId == null) {
      shorts = [];
      shortsError = "Production house ID not found.";
      shortsTotalItems = 0;
      shortsTotalPages = 0;
      shortsCurrentPage = 0;
      notifyListeners();
      return;
    }

    final url = ApiConstant.shortsByMediaHouse(
      mediaHouseId,
      keyword: keyword,
      page: page,
      size: size,
    );
    await _fetchShortsFromUrl(url);
    if (shorts.isEmpty && (shortsError != null && shortsError!.isNotEmpty)) {
      // Fallback to legacy endpoint if v2 returns error
      final fallbackUrl = ApiConstant.shortsMaster(
        mediaHouseId,
        keyword: keyword,
        page: page,
        size: size,
      );
      await _fetchShortsFromUrl(fallbackUrl);
    }
  }

  Future<void> fetchTrendingShorts({
    String? lang,
    int page = 0,
    int size = 10,
  }) async {
    final url = ApiConstant.shortsTrending(
      lang: lang,
      page: page,
      size: size,
    );
    await _fetchShortsFromUrl(url);
  }

  Future<void> fetchShortsByDateRange({
    required DateTime startDate,
    required DateTime endDate,
    int page = 0,
    int size = 10,
  }) async {
    final localSharePreferences = LocalSharePreferences();
    final mediaHouse = await localSharePreferences.getMediaHouse();
    final mediaHouseId = mediaHouse?.id;
    if (mediaHouseId == null) {
      shorts = [];
      shortsError = "Production house ID not found.";
      shortsTotalItems = 0;
      shortsTotalPages = 0;
      shortsCurrentPage = 0;
      notifyListeners();
      return;
    }

    final url = ApiConstant.filterShorts(
      mediaHouseId: mediaHouseId,
      startDate: _formatDate(startDate),
      endDate: _formatDate(endDate),
      page: page,
      size: size,
    );
    await _fetchShortsFromUrl(url);
  }

  String _formatDate(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final yyyy = date.year.toString();
    return "$dd/$mm/$yyyy";
  }

  Future<void> fetchGroupedLanguages({bool force = false}) async {
    if (_languageOptionsRequest != null) return _languageOptionsRequest!;
    if (!force && _groupedLanguageOptions.isNotEmpty) return;

    _isLanguageOptionsLoading = true;
    _languageOptionsError = null;
    notifyListeners();

    _languageOptionsRequest = () async {
      try {
        final apiHelper = ApiHelper();
        final response =
            await apiHelper.getApi(ApiConstant.allLanguagesWithGrouping);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception(
            'Language API failed with status ${response.statusCode}',
          );
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw Exception('Language API returned invalid data');
        }
        _groupedLanguageOptions =
            LanguageGroupResponse.fromJson(decoded).toGroupedNames();
      } catch (error) {
        _languageOptionsError = 'Failed to load languages';
        debugPrint('Short Language Fetch Error -> $error');
      } finally {
        _isLanguageOptionsLoading = false;
        _languageOptionsRequest = null;
        notifyListeners();
      }
    }();

    return _languageOptionsRequest!;
  }

  Future<void> _fetchShortsFromUrl(String url) async {
    final requestId = ++_shortsRequestSerial;
    try {
      isLoading = true;
      shortsError = null;
      notifyListeners();

      final apiHelper = ApiHelper();
      final response = await apiHelper.getApi(url);
      final data = jsonDecode(response.body);
      final shortMasterResponse = ShortMasterResponse.fromJson(data);

      if (requestId != _shortsRequestSerial) return;

      shorts = shortMasterResponse.data?.miniSeries ?? [];
      shortsTotalItems = shortMasterResponse.data?.totalItems ?? shorts.length;
      shortsTotalPages = shortMasterResponse.data?.totalPages ?? 1;
      shortsCurrentPage = shortMasterResponse.data?.currentPage ?? 0;
    } catch (e) {
      if (requestId != _shortsRequestSerial) return;
      shorts.clear();
      shortsTotalItems = 0;
      shortsTotalPages = 0;
      shortsCurrentPage = 0;
      shortsError = "Failed to fetch shorts.";
      print("Shorts Fetch Error -> $e");
    } finally {
      if (requestId == _shortsRequestSerial) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  int? _extractShortId(dynamic data) {
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    final candidates = [
      map["id"],
      map["shortId"],
      map["shortMasterId"],
    ];
    for (final value in candidates) {
      if (value is int) return value;
      if (value is String) {
        final parsed = int.tryParse(value);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  /// Creates a Mini Series (short master). Success is decided only by the
  /// HTTP status (any 2xx, e.g. 201 Created) and the body's `success` flag;
  /// parsing the returned record or refreshing the list can never turn a
  /// successful create into a reported failure. The backend's `message` is
  /// returned for display in both cases.
  Future<ShortCreateResult> createShortMasterWithResult(
      Map<String, dynamic> body) async {
    isLoading = true;
    notifyListeners();
    try {
      final dynamic response;
      try {
        response =
            await ApiHelper().postApiWithBody(ApiConstant.addShortMaster, body);
      } on TimeoutException {
        return const ShortCreateResult.failure(
            'The request timed out. Please check your connection and try again.');
      } on http.ClientException catch (e) {
        // Network failure, or (on web) a response the browser could not
        // read. The series may still have been created on the server.
        debugPrint("Add Short Master network error -> $e");
        return const ShortCreateResult.failure(
            'Could not reach the server. Please check your connection and '
            'refresh the list before trying again, as the Mini Series may '
            'already have been created.');
      } catch (e) {
        debugPrint("Add Short Master request error -> $e");
        return const ShortCreateResult.failure(
            'Mini Series could not be created because of an unexpected '
            'error. Please check the list before trying again.');
      }

      final status = response.statusCode as int;
      final decoded = decodeJsonBody(response);
      final map = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      final message = map?['message']?.toString().trim();
      final hasMessage = message != null && message.isNotEmpty;
      debugPrint("Add Short Master Code -> $status");
      debugPrint("Add Short Master Response -> ${response.body}");

      if (status >= 200 && status < 300 && map == null) {
        // Accepted but unreadable: likely created. Refresh so the user sees
        // it rather than retrying into a duplicate.
        try {
          await fetchShorts();
        } catch (_) {}
        return const ShortCreateResult.failure(
            'The server returned an unexpected response. The Mini Series may '
            'have been created; please check the list before trying again.');
      }
      final ok = status >= 200 && status < 300 && map?['success'] != false;
      if (!ok) {
        return ShortCreateResult.failure(hasMessage
            ? message
            : _createFailureFallback(status, malformed: map == null));
      }

      ShortModel? created;
      int? id;
      final data = map?['data'];
      if (data is Map) {
        id = _extractShortId(data);
        try {
          created = ShortModel.fromJson(Map<String, dynamic>.from(data));
          created.id ??= id;
        } catch (e) {
          // An unexpected field shape must not hide a successful create.
          debugPrint("Add Short Master: could not parse created record -> $e");
        }
      }

      try {
        await fetchShorts();
      } catch (e) {
        debugPrint("Add Short Master: list refresh failed -> $e");
      }

      return ShortCreateResult.success(
        short: created,
        shortId: created?.id ?? id,
        message: hasMessage ? message : 'Mini Series created successfully',
      );
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Kept for existing callers: the created record, or null on failure.
  Future<ShortModel?> createShortMaster(Map<String, dynamic> body) async {
    final result = await createShortMasterWithResult(body);
    if (!result.isSuccess) return null;
    return result.short ??
        (result.shortId != null ? (ShortModel()..id = result.shortId) : null);
  }

  Future<bool> addShortMaster(Map<String, dynamic> body) async {
    return (await createShortMasterWithResult(body)).isSuccess;
  }

  /// Decodes a JSON response body as UTF-8 regardless of the Content-Type
  /// charset (the API omits it, so `response.body` would be Latin-1 and turn
  /// "–" or Hindi titles into mojibake). Null when empty or not JSON.
  @visibleForTesting
  static dynamic decodeJsonBody(dynamic response) {
    try {
      final bytes = response.bodyBytes as List<int>;
      if (bytes.isEmpty) return null;
      return jsonDecode(utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      try {
        final text = (response.body as String).trim();
        return text.isEmpty ? null : jsonDecode(text);
      } catch (_) {
        return null;
      }
    }
  }

  static String _createFailureFallback(int status, {required bool malformed}) {
    switch (status) {
      case 400:
        return 'Some Mini Series details are invalid. Please review the form.';
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have permission to add a Mini Series.';
      case 404:
        return 'The Mini Series service was not found. Please try again later.';
      case 409:
        return 'This Mini Series already exists.';
      default:
        if (status >= 500) {
          return 'The server could not create the Mini Series. Please try again later.';
        }
        return malformed
            ? 'Unexpected response from the server. Please refresh the list before trying again.'
            : 'Mini Series could not be created. Please try again.';
    }
  }

  /// Marks a cast/crew member map as already saved for its short.
  static const savedMemberKey = '_saved';

  Future<bool> saveShortCastCrewMembers({
    required int shortId,
    required List<Map<String, String>> members,
  }) async {
    if (shortId <= 0) {
      debugPrint("Invalid short ID for cast/crew save.");
      return false;
    }
    if (members.isEmpty) return true;

    final apiHelper = ApiHelper();
    for (final member in members) {
      // Saved by an earlier attempt (the same maps are passed on retry):
      // never post it twice.
      if (member[savedMemberKey] == 'true') continue;
      final payload = {
        "castId": 0,
        "contentId": 0,
        "description": (member["description"] ?? "").trim(),
        "image": (member["image"] ?? "").trim(),
        "name": (member["name"] ?? "").trim(),
        "role": (member["role"] ?? "").trim(),
        "seasonId": 0,
        "shortId": shortId,
      };

      try {
        final response =
            await apiHelper.postApiWithBody(ApiConstant.saveCast, payload);
        debugPrint("Save Short Cast/Crew Request -> ${jsonEncode(payload)}");
        debugPrint("Save Short Cast/Crew Code -> ${response.statusCode}");
        debugPrint("Save Short Cast/Crew Response -> ${response.body}");

        if (response.statusCode != 200 &&
            response.statusCode != 201 &&
            response.statusCode != 202) {
          return false;
        }

        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded["success"] == false) {
          return false;
        }
        member[savedMemberKey] = 'true';
      } catch (e, s) {
        debugPrint("Save Short Cast/Crew Exception -> $e");
        debugPrintStack(stackTrace: s);
        return false;
      }
    }

    return true;
  }

  // ==========================================
  // FETCH CAST BY SHORT ID
  // ==========================================
  List<Map<String, dynamic>> _shortCastList = [];
  bool _isLoadingShortCast = false;
  List<Map<String, dynamic>> get shortCastList => _shortCastList;
  bool get isLoadingShortCast => _isLoadingShortCast;

  Future<void> fetchCastByShortId(int shortId) async {
    if (shortId <= 0) {
      _shortCastList = [];
      notifyListeners();
      return;
    }
    _isLoadingShortCast = true;
    notifyListeners();
    final apiHelper = ApiHelper();
    try {
      final apiUrl = ApiConstant.getCastByShortId(shortId);
      final response = await apiHelper.getApi(apiUrl);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        final list = decoded["data"] ?? decoded["cast"] ?? decoded;
        if (list is List) {
          _shortCastList = list
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
        } else {
          _shortCastList = [];
        }
      } else {
        _shortCastList = [];
      }
    } catch (e) {
      debugPrint("Error fetching cast by shortId: $e");
      _shortCastList = [];
    } finally {
      _isLoadingShortCast = false;
      notifyListeners();
    }
  }

  Future<bool> deleteShortMaster({
    required int shortId,
    void Function(String message)? onMessage,
  }) async {
    try {
      isLoading = true;
      notifyListeners();

      final url = "${ApiConstant.deleteShortMaster}/$shortId";

      debugPrint("DELETE SHORT → $url");

      ApiHelper apiHelper = ApiHelper();
      var response = await apiHelper.deleteApi(url);

      debugPrint("Delete Response Code → ${response.statusCode}");
      debugPrint("Delete Response Body → ${response.body}");

      final Map<String, dynamic> data = jsonDecode(response.body);

      /// ✅ SUCCESS
      if (data["success"] == true) {
        onMessage?.call(data["message"] ?? "Short deleted successfully");

        /// 🔄 Refresh list safely
        await fetchShorts();

        isLoading = false;
        notifyListeners();
        return true;
      }

      /// ❌ FAILURE (API responded but success=false)
      onMessage?.call(
        data["message"] ?? "Failed to delete short",
      );
    } catch (e, s) {
      debugPrint("Delete Short Exception → $e");
      debugPrintStack(stackTrace: s);

      onMessage?.call("Something went wrong while deleting short");
    }

    isLoading = false;
    notifyListeners();
    return false;
  }

  /*Future<bool> updateShortMaster({
    required int shortId,
    required Map<String, dynamic> body,
    void Function(String message)? onMessage,
  }) async {
    try {
      isLoading = true;
      notifyListeners();

      final url = Uri.parse(
        "${ApiConstant.updateShortMaster}/$shortId",
      );

      debugPrint("UPDATE SHORT → $url");
      debugPrint("BODY → ${jsonEncode(body)}");

      final response = await http.put(
        url,
        headers: {
          "Content-Type": "application/json",
        },
        body: jsonEncode(body),
      );

      debugPrint("Response Code → ${response.statusCode}");
      debugPrint("Response Body → ${response.body}");

      final Map<String, dynamic> data = jsonDecode(response.body);

      /// ✅ SUCCESS
      if (data["success"] == true) {
        onMessage?.call(data["message"] ?? "Short updated successfully");

        /// Update local model if backend returns updated short
        if (data["data"] != null) {
          shortDetail = ShortDetailResponse.fromJson(data["data"]);
        }

        /// 🔄 Refresh list
        await fetchShorts();

        isLoading = false;
        notifyListeners();
        return true;
      }

      /// ❌ API returned success=false
      onMessage?.call(
        data["message"] ?? "Failed to update short",
      );
    } catch (e, s) {
      debugPrint("Update Short Exception → $e");
      debugPrintStack(stackTrace: s);

      onMessage?.call("Something went wrong while updating short");
    }

    isLoading = false;
    notifyListeners();
    return false;
  }*/

  /// Optimistic remove
  void removeShortLocally(int shortId) {
    shorts.removeWhere((s) => s.id == shortId);
    notifyListeners();
  }

  /// Undo restore
  void restoreShort(ShortModel short, int index) {
    shorts.insert(index, short);
    notifyListeners();
  }

  bool isSubmitting = false;

  /// Creates one Mini Series part. Success only when the API confirms it
  /// (2xx and `success` not false); the backend's message is returned either
  /// way so the UI can show it.
  Future<PartCreateResult> createShortPartWithResult(
      Map<String, dynamic> body) async {
    isSubmitting = true;
    notifyListeners();
    try {
      debugPrint("Create Short Part Body -> ${jsonEncode(body)}");
      final response =
          await ApiHelper().postApiWithBody(ApiConstant.createShortPart, body);
      final status = response.statusCode as int;
      debugPrint("Create Short Part Code -> $status");
      debugPrint("Create Short Part Response -> ${response.body}");
      final decoded = decodeJsonBody(response);
      final map = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      final message = map?['message']?.toString().trim() ?? '';
      if (status >= 200 && status < 300 && map?['success'] != false) {
        return PartCreateResult(
            true, message.isNotEmpty ? message : 'Part created successfully.');
      }
      return PartCreateResult(
          false,
          partCreateFailureMessage(
            status: status,
            backendMessage: message,
            body: body,
          ));
    } on TimeoutException {
      return const PartCreateResult(false,
          'The request timed out. Please check your connection and try again.');
    } on http.ClientException catch (e) {
      debugPrint("Create Short Part network error -> $e");
      return const PartCreateResult(false,
          'Could not reach the server. Please check your connection and try again.');
    } catch (e) {
      debugPrint("Create Short Part Error: $e");
      return const PartCreateResult(false,
          'The part could not be created because of an unexpected error.');
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  /// Kept for existing callers.
  Future<bool> createShortPart(Map<String, dynamic> body) async =>
      (await createShortPartWithResult(body)).isSuccess;

  static final _dbErrorPattern = RegExp(
      r'could not execute statement|DataException|SQL \[|ConstraintViolation',
      caseSensitive: false);

  /// Text to show for a rejected part. The backend's own message is used,
  /// except for raw database errors (e.g. Hibernate `DataException: could
  /// not execute statement`), which are replaced by a readable explanation
  /// that points at an over-long field when one is present.
  @visibleForTesting
  static String partCreateFailureMessage({
    required int status,
    required String backendMessage,
    required Map<String, dynamic> body,
  }) {
    final isDbError = _dbErrorPattern.hasMatch(backendMessage);
    if (!isDbError) {
      if (backendMessage.isNotEmpty) return backendMessage;
      return switch (status) {
        400 => 'Some part details are invalid. Please review them.',
        401 => 'Your session has expired. Please sign in again.',
        403 => 'You do not have permission to add parts to this Mini Series.',
        404 => 'The Mini Series was not found.',
        _ when status >= 500 =>
          'The server could not save this part. Please try again later.',
        _ => 'The part could not be created. Please try again.',
      };
    }
    // Default JPA String columns are VARCHAR(255); name any text over it.
    final tooLong = <String>[
      for (final key in const ['title', 'description', 'thumbnail', 'videoUrl'])
        if ((body[key]?.toString().length ?? 0) > 255)
          '$key (${body[key].toString().length} characters)',
    ];
    return tooLong.isEmpty
        ? 'The server could not save this part (a value was rejected by the database).'
        : 'The server could not save this part: ${tooLong.join(', ')} is longer '
            'than the server currently accepts (likely 255 characters). '
            'Shorten it and submit again.';
  }

  bool isDetailLoading = false;
  String? detailError;

  Future<void> fetchShortDetail({
    required int shortId,
    required int userId,
  }) async {
    try {
      isDetailLoading = true;
      detailError = null;
      notifyListeners();

      var url = ApiConstant.shortsDetails(shortId, userId);
      ApiHelper apiHelper = ApiHelper();
      var response = await apiHelper.getApi(url);

      if (response.statusCode == 200) {
        // UTF-8 even without a charset header (titles like "Yeshu – …").
        final decoded = decodeJsonBody(response);
        final res = ShortDetailResponse.fromJson(decoded);
        shortDetail = res;
      } else {
        detailError = "Failed to load short details";
      }
    } catch (e) {
      // Technical details go to the debug log, not to the user.
      debugPrint('Mini series detail load failed: $e');
      detailError =
          'Unable to load the mini series details. Please try again.';
    } finally {
      isDetailLoading = false;
      notifyListeners();
    }
  }

  bool isPartDeleting = false;
  Future<bool> deleteShortPart({
    required String partId,
  }) async {
    try {
      isPartDeleting = true;
      notifyListeners();

      final url = "${ApiConstant.deletePart(partId)}";
      ApiHelper apiHelper = ApiHelper();
      var response = await apiHelper.deleteApi(url);
      debugPrint(response.body);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded['success'] == true) {
          return true;
        } else {
          debugPrint("❌ Delete part failed: ${decoded['message']}");
          return false;
        }
      } else {
        debugPrint("❌ Delete part HTTP error: ${response.statusCode}");
        return false;
      }
    } catch (e) {
      debugPrint("❌ Delete part exception: $e");
      return false;
    } finally {
      isPartDeleting = false;
      notifyListeners();
    }
  }

  /// True for a 2xx response whose JSON body does not report
  /// `success: false` (the API returns 200 with success:false on rejection).
  @visibleForTesting
  static bool isApiSuccess(dynamic response) {
    final code = response.statusCode as int;
    if (code < 200 || code >= 300) return false;
    try {
      final decoded = jsonDecode(response.body as String);
      if (decoded is Map &&
          (decoded['success'] == false || decoded['isSuccess'] == false)) {
        return false;
      }
    } catch (_) {}
    return true;
  }

  /// The server's own explanation from a response body, or null. Reads the
  /// API's `message`, Spring's default error body (`errors[]`, `error`),
  /// problem+json (`detail`, `title`) and a nested `data.message`.
  static String? backendMessageOf(dynamic response) {
    final decoded = decodeJsonBody(response);
    if (decoded is String && decoded.trim().isNotEmpty) return decoded.trim();
    if (decoded is! Map) return null;
    String? text(dynamic v) {
      final t = v?.toString().trim();
      return (t == null || t.isEmpty || t == 'null') ? null : t;
    }

    final errors = decoded['errors'];
    final errorList = errors is List
        ? [
            for (final e in errors)
              if (e is Map)
                text(e['defaultMessage'] ?? e['message']) == null
                    ? null
                    : [
                        if (text(e['field']) != null) '${e['field']}:',
                        text(e['defaultMessage'] ?? e['message']),
                      ].join(' ')
              else
                text(e),
          ].whereType<String>().toList()
        : const <String>[];
    final data = decoded['data'];
    return text(decoded['message']) ??
        (errorList.isEmpty ? null : errorList.join('; ')) ??
        text(decoded['detail']) ??
        text(decoded['errorMessage']) ??
        (data is Map ? text(data['message']) : null) ??
        text(decoded['error']) ??
        text(decoded['title']);
  }

  /// Message for a status the backend did not explain.
  @visibleForTesting
  static String statusFallbackMessage(int status, String what) {
    switch (status) {
      case 400:
        return '$what was rejected by the server (400 Bad Request).';
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have permission to update this $what.';
      case 404:
        return '$what was not found (404). It may have been deleted.';
      case 409:
        return '$what conflicts with existing data (409).';
    }
    if (status >= 500) {
      return 'The server could not save the $what (HTTP $status).';
    }
    return '$what could not be updated (HTTP $status).';
  }

  /// PUT [url] with [body]: success only when the API confirms it (2xx and
  /// `success` not false). The backend's own message is returned either way;
  /// fallbacks are used only when the server sent none.
  Future<ShortApiResult> _putWithResult(
    String url,
    Map<String, dynamic> body, {
    required String what,
    required String successFallback,
    String? Function(int status, String? message)? failureMessage,
  }) async {
    if (isSubmitting) {
      return const ShortApiResult(false, 'An update is already in progress.');
    }
    isSubmitting = true;
    notifyListeners();
    // Development log: endpoint, method, payload, status, body, message.
    // Headers (with the auth token) are never logged.
    debugPrint("[$what update] PUT $url");
    debugPrint("[$what update] payload: ${jsonEncode(body)}");
    try {
      final response = await ApiHelper().putApiWithBody(url, body);
      final status = response.statusCode as int;
      final message = backendMessageOf(response);
      debugPrint("[$what update] status: $status");
      debugPrint("[$what update] response: ${response.body}");
      debugPrint("[$what update] message: $message");
      if (isApiSuccess(response)) {
        return ShortApiResult(true, message ?? successFallback);
      }
      return ShortApiResult(
        false,
        failureMessage?.call(status, message) ??
            message ??
            statusFallbackMessage(status, what),
      );
    } on TimeoutException {
      debugPrint("[$what update] timed out");
      return const ShortApiResult(false,
          'The request timed out. Please check your connection and try again.');
    } on http.ClientException catch (e) {
      debugPrint("[$what update] network error: $e");
      return const ShortApiResult(false,
          'Could not reach the server. Please check your connection and try again.');
    } catch (e) {
      debugPrint("[$what update] failed: $e");
      return ShortApiResult(
          false, 'The $what could not be updated: ${e.runtimeType}.');
    } finally {
      isSubmitting = false;
      notifyListeners();
    }
  }

  /// Existing Update Short Part API (PUT /api/short-parts/{id}).
  Future<ShortApiResult> updateShortPartWithResult(
          Map<String, dynamic> body, String partId) =>
      _putWithResult(
        "${ApiConstant.baseUrl}api/short-parts/$partId",
        body,
        what: 'Episode',
        successFallback: 'Episode updated successfully',
        // A raw database error names no field; say which value is too long.
        failureMessage: (status, message) =>
            message != null && _dbErrorPattern.hasMatch(message)
                ? partCreateFailureMessage(
                    status: status, backendMessage: message, body: body)
                : null,
      );

  Future<bool> updateShortPart(
          Map<String, dynamic> body, String partId) async =>
      (await updateShortPartWithResult(body, partId)).isSuccess;

  /// Existing Update Short Master API (PUT /api/shortsMaster/{id}).
  Future<ShortApiResult> updateShortMasterWithResult(
          Map<String, dynamic> body, String shortId) =>
      _putWithResult(
        "${ApiConstant.baseUrl}api/shortsMaster/$shortId",
        body,
        what: 'Mini Series',
        successFallback: 'Mini Series updated successfully',
      );

  Future<bool> updateShortMaster(
          Map<String, dynamic> body, String shortId) async =>
      (await updateShortMasterWithResult(body, shortId)).isSuccess;

  // ===========================================================================
  // Edit Short Part: full record
  // ===========================================================================

  /// The full part record (description, audio and subtitle are not in the
  /// series detail's part list). Null when it could not be loaded.
  Future<ShortPartModel?> fetchShortPartById(String partId) async {
    try {
      final response =
          await ApiHelper().getApi(ApiConstant.shortPartById(partId));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final decoded = decodeJsonBody(response);
      final data =
          decoded is Map && decoded['data'] is Map ? decoded['data'] : decoded;
      if (data is! Map || (decoded is Map && decoded['success'] == false)) {
        return null;
      }
      return ShortPartModel.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint("Load short part $partId failed: $e");
      return null;
    }
  }

  // ===========================================================================
  // Edit Mini Series: cast & crew (existing Cast APIs, shortId-linked)
  // ===========================================================================

  /// Raw cast records of a short, or null when they could not be loaded
  /// (callers must then not delete anything, since nothing is known).
  Future<List<Map<String, dynamic>>?> loadShortCastRecords(int shortId) async {
    if (shortId <= 0) return null;
    try {
      final response =
          await ApiHelper().getApi(ApiConstant.getCastByShortId(shortId));
      // A series without cast is answered with 404 by some endpoints.
      if (response.statusCode == 404) return const [];
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = decodeJsonBody(response);
      final list = decoded is Map
          ? (decoded["data"] ?? decoded["cast"] ?? const [])
          : decoded;
      if (list is! List) return const [];
      return [
        for (final m in list.whereType<Map>()) Map<String, dynamic>.from(m)
      ];
    } catch (e) {
      debugPrint("Load short cast failed: $e");
      return null;
    }
  }

  /// Splits stored cast records into form entries. The cast API has no
  /// cast/crew flag, so a record is crew when it says so (`isCrew`) or when
  /// its name is in the series' `crewList` (the names saved as crew).
  static ShortCastForm mapShortCastRecords(
    List<Map<String, dynamic>> records, {
    List<String>? crewNames,
  }) {
    final crewSet = {
      for (final n in crewNames ?? const <String>[]) n.trim().toLowerCase()
    };
    final casts = <Map<String, String>>[];
    final crews = <Map<String, String>>[];
    final loaded = <int, Map<String, String>>{};
    for (final item in records) {
      final name = (item["name"] ?? item["castName"] ?? "").toString().trim();
      final isCrew = item["isCrew"] == true ||
          item["isCrew"] == "true" ||
          item["crew"] == true ||
          crewSet.contains(name.toLowerCase());
      final castId = int.tryParse('${item["castId"] ?? item["id"] ?? ''}');
      final map = <String, String>{
        "name": name,
        "role": (item["role"] ?? item["castRole"] ?? "").toString().trim(),
        "image": (item["image"] ?? item["imageUrl"] ?? "").toString().trim(),
        "description": (item["description"] ?? "").toString().trim(),
        if (castId != null && castId > 0)
          VideoProvider.castMemberIdKey: '$castId',
        VideoProvider.castMemberCrewKey: isCrew ? 'true' : 'false',
      };
      if (castId != null && castId > 0) {
        loaded[castId] = Map<String, String>.from(map);
      }
      (isCrew ? crews : casts).add(map);
    }
    return ShortCastForm(casts: casts, crews: crews, loaded: loaded);
  }

  /// Cast and crew of a series for the detail page: the stored cast
  /// records (with image, role and description) split by the series'
  /// `crewList`, plus any name saved only on the series itself
  /// (`castList` / `crewList`) as a name-only entry. Duplicates (same kind,
  /// name and role, ignoring case; or a name-only entry already shown) are
  /// dropped. [records] null = cast API unavailable: names only.
  static ({List<Map<String, String>> cast, List<Map<String, String>> crew})
      castCrewForDisplay({
    required List<Map<String, dynamic>>? records,
    List<String>? castNames,
    List<String>? crewNames,
  }) {
    final form = mapShortCastRecords(records ?? const [], crewNames: crewNames);
    String norm(String? v) => (v ?? '').trim().toLowerCase();
    List<Map<String, String>> unique(
        List<Map<String, String>> members, List<String>? extraNames) {
      final seen = <String>{};
      final names = <String>{};
      final out = <Map<String, String>>[];
      for (final m in members) {
        if (norm(m['name']).isEmpty) continue;
        if (seen.add('${norm(m['name'])}|${norm(m['role'])}')) {
          names.add(norm(m['name']));
          out.add(m);
        }
      }
      for (final n in extraNames ?? const <String>[]) {
        if (norm(n).isEmpty || !names.add(norm(n))) continue;
        out.add({'name': n.trim(), 'role': '', 'image': '', 'description': ''});
      }
      return out;
    }

    final crewSet = {for (final n in crewNames ?? const <String>[]) norm(n)};
    return (
      cast: unique(form.casts, [
        for (final n in castNames ?? const <String>[])
          if (!crewSet.contains(norm(n))) n
      ]),
      crew: unique(form.crews, crewNames),
    );
  }

  /// Gives form entries without an ID the ID of the stored record with the
  /// same kind, name and role (e.g. created by a save that later failed), so
  /// a retry updates that record instead of inserting it again.
  static void attachStoredCastIds(
    List<Map<String, String>> members,
    Map<int, Map<String, String>> loaded, {
    required bool crew,
  }) {
    String norm(String? v) => (v ?? '').trim().toLowerCase();
    final taken = {
      for (final m in members)
        if (int.tryParse(m[VideoProvider.castMemberIdKey] ?? '') != null)
          int.parse(m[VideoProvider.castMemberIdKey]!)
    };
    for (final m in members) {
      if (int.tryParse(m[VideoProvider.castMemberIdKey] ?? '') != null) {
        continue;
      }
      for (final entry in loaded.entries) {
        if (taken.contains(entry.key)) continue;
        final r = entry.value;
        if ((r[VideoProvider.castMemberCrewKey] == 'true') == crew &&
            norm(r['name']) == norm(m['name']) &&
            norm(r['role']) == norm(m['role'])) {
          m[VideoProvider.castMemberIdKey] = '${entry.key}';
          taken.add(entry.key);
          break;
        }
      }
    }
  }

  /// Saves a series' cast and crew through the existing Cast APIs without
  /// duplicates: changed members are updated (PUT /api/Cast/Update),
  /// removed ones deleted (DELETE /api/deleteCastBy/{id}) and only new ones
  /// inserted (POST /api/saveCast), all linked by `shortId`.
  Future<ShortApiResult> syncShortCastCrew({
    required int shortId,
    required Map<int, Map<String, String>> loaded,
    required bool loadedForShort,
    required List<Map<String, String>> casts,
    required List<Map<String, String>> crews,
  }) async {
    final plan = VideoProvider.planCastSync(
      loaded: loaded,
      loadedForContent: loadedForShort,
      casts: casts,
      crews: crews,
    );
    if (plan.isEmpty) return const ShortApiResult(true, '');
    final apiHelper = ApiHelper();
    Map<String, dynamic> body(Map<String, String> m, int castId) => {
          "castId": castId,
          "contentId": 0,
          "description": (m["description"] ?? "").trim(),
          "image": (m["image"] ?? "").trim(),
          "name": (m["name"] ?? "").trim(),
          "role": (m["role"] ?? "").trim(),
          "seasonId": 0,
          "shortId": shortId,
        };
    String fail(dynamic res, String fallback) =>
        backendMessageOf(res) ?? fallback;
    try {
      for (final m in plan.updates) {
        final id = int.parse(m[VideoProvider.castMemberIdKey]!);
        final res =
            await apiHelper.putApiWithBody(ApiConstant.updateCast, body(m, id));
        if (!isApiSuccess(res)) {
          return ShortApiResult(
              false, fail(res, 'Failed to update ${m["name"]}.'));
        }
      }
      for (final id in plan.deletes) {
        final res = await apiHelper.deleteApi(ApiConstant.deleteCastById(id));
        if (!isApiSuccess(res)) {
          return ShortApiResult(
              false, fail(res, 'Failed to remove a cast/crew member.'));
        }
      }
      for (final m in plan.creates) {
        final res =
            await apiHelper.postApiWithBody(ApiConstant.saveCast, body(m, 0));
        if (!isApiSuccess(res)) {
          return ShortApiResult(
              false, fail(res, 'Failed to save ${m["name"]}.'));
        }
      }
    } catch (e) {
      debugPrint("Short cast/crew sync failed: $e");
      return const ShortApiResult(
          false, 'Cast and crew could not be saved. Check your connection.');
    }
    return const ShortApiResult(true, '');
  }

  // ===========================================================================
  // Audio / subtitle files (same endpoints and response fields as Add Content)
  // ===========================================================================

  /// Checks an audio or subtitle file with Add Content's rules.
  static String? validateShortMediaFile({
    required String fileName,
    required int sizeInBytes,
    required ShortMediaKind kind,
  }) {
    final dot = fileName.lastIndexOf('.');
    final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    final mb = sizeInBytes / (1024 * 1024);
    if (kind == ShortMediaKind.audio) {
      if (!shortAudioExtensions.contains(ext)) {
        return 'Audio must be MP3, WAV, AAC, or M4A.';
      }
      if (mb > 100) return 'Audio must be 100 MB or smaller.';
    } else {
      if (!shortSubtitleExtensions.contains(ext)) {
        return 'Subtitle must be SRT or VTT.';
      }
      if (mb > 2) return 'Subtitle file must be 2 MB or smaller.';
    }
    return null;
  }

  static const shortAudioExtensions = ['mp3', 'wav', 'aac', 'm4a'];
  static const shortSubtitleExtensions = ['srt', 'vtt'];

  /// Uploads an audio (POST video-metadata/audio/extract → data.fullUrl) or
  /// subtitle (POST video-metadata/subtitle/upload → data.fileUrl) file.
  Future<ShortMediaUploadResult> uploadShortMediaFile({
    required Uint8List bytes,
    required String fileName,
    required ShortMediaKind kind,
  }) async {
    final invalid = validateShortMediaFile(
        fileName: fileName, sizeInBytes: bytes.lengthInBytes, kind: kind);
    if (invalid != null) return ShortMediaUploadResult.failure(invalid);
    final isAudio = kind == ShortMediaKind.audio;
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(isAudio
            ? ApiConstant.uploadAudioMetadata
            : ApiConstant.uploadSubtitle),
      )
        ..headers.addAll(await AuthService.authHeaders(includeJson: false))
        ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: fileName));
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      final decoded = decodeJsonBody(response);
      final message = backendMessageOf(response);
      final ok = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          !(decoded is Map && decoded['success'] == false) &&
          // The audio endpoint must explicitly confirm (as in Add Content).
          (!isAudio || (decoded is Map && decoded['success'] == true));
      final data = decoded is Map ? decoded['data'] : null;
      final url =
          (data is Map ? (isAudio ? data['fullUrl'] : data['fileUrl']) : null)
              ?.toString()
              .trim();
      if (!ok) {
        return ShortMediaUploadResult.failure(message ??
            '${isAudio ? 'Audio' : 'Subtitle'} upload failed (HTTP ${response.statusCode}).');
      }
      if (url == null || url.isEmpty) {
        return ShortMediaUploadResult.failure(
            '${isAudio ? 'Audio' : 'Subtitle'} uploaded, but the server did not return a file URL.');
      }
      return ShortMediaUploadResult.success(url, message);
    } catch (e) {
      debugPrint("Short ${kind.name} upload failed: $e");
      return ShortMediaUploadResult.failure(
          'Unable to upload the ${isAudio ? 'audio' : 'subtitle'}. Please try again.');
    }
  }
}

/// Outcome of an update call, with the message to show.
class ShortApiResult {
  final bool isSuccess;
  final String message;
  const ShortApiResult(this.isSuccess, this.message);
}

/// Cast and crew of a series split for the edit form, plus the stored
/// records by castId (what a save compares against).
class ShortCastForm {
  final List<Map<String, String>> casts;
  final List<Map<String, String>> crews;
  final Map<int, Map<String, String>> loaded;
  const ShortCastForm({
    required this.casts,
    required this.crews,
    required this.loaded,
  });
}

enum ShortMediaKind { audio, subtitle }

class ShortMediaUploadResult {
  final String? url;
  final String? message;
  final String? error;
  const ShortMediaUploadResult.success(this.url, this.message) : error = null;
  const ShortMediaUploadResult.failure(this.error)
      : url = null,
        message = null;
  bool get isSuccess => url != null;
}

/// Outcome of creating a Mini Series (short master).
class ShortCreateResult {
  final bool isSuccess;
  final ShortModel? short;
  final int? shortId;

  /// Backend message (or a specific fallback) to show the user.
  final String message;

  const ShortCreateResult.success({
    this.short,
    this.shortId,
    required this.message,
  }) : isSuccess = true;

  const ShortCreateResult.failure(this.message)
      : isSuccess = false,
        short = null,
        shortId = null;
}

/// Outcome of creating a Mini Series part, with the message to show.
class PartCreateResult {
  final bool isSuccess;
  final String message;
  const PartCreateResult(this.isSuccess, this.message);
}
