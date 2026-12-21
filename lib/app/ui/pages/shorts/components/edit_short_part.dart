import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'add_short_master.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:media_house/app/widget/custom_textfield.dart';
import 'package:media_house/device/utils/ResponsiveWidget.dart';
import 'package:provider/provider.dart';
import 'package:universal_html/html.dart' as html;

import '../../../../../data/models/response/content_image_upload_response.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../../data/models/response/signed_playback.dart';
import '../../../../core/constant/api_constant.dart';
import '../../../../core/upload/s3_multipart_upload_service.dart';
import '../../../../core/utils/image_validation_service.dart';
import '../../../../core/utils/upload_file_name.dart';
import '../../../../provider/shorts_provider.dart';
import '../../../../widget/show_toast.dart';
import '../../../widget/multipart_upload_progress_widget.dart';
import '../../secure_content_page.dart';
import '../../uploadContent_page/component/upload_form_helpers.dart';

/// Edit one Mini Series episode (Short Part), laid out like Add Content.
///
/// Every saved value is shown (the full part record is loaded, since the
/// series detail's part list lacks description, audio and subtitle). The
/// episode video is replaced through the same S3 multipart chunk upload as
/// Add Content; the part keeps its current video until the upload completes,
/// and the existing Update Short Part API is called only on Save. Pops
/// `true` after a successful save.
class EditShortPartDialog extends StatefulWidget {
  final int shortId;
  final ShortPartModel part;

  /// Part numbers used by the series' other episodes (must stay unique).
  final List<int> otherPartNumbers;

  /// The series' total episodes (0 = unknown), the highest allowed number.
  final int totalParts;

  const EditShortPartDialog({
    super.key,
    required this.shortId,
    required this.part,
    this.otherPartNumbers = const [],
    this.totalParts = 0,
  });

  /// The existing Update Short Part request (PUT /api/short-parts/{id},
  /// ShortPart). Fields the episode was opened with are sent back unchanged;
  /// a field whose stored value is unknown ([fullRecordLoaded] false) is left
  /// out unless the user set it, so it is never overwritten with null.
  @visibleForTesting
  static Map<String, dynamic> buildUpdateBody({
    required ShortPartModel original,
    required int shortId,
    required bool fullRecordLoaded,
    required String title,
    required String description,
    required int partNumber,
    required num coins,
    required String videoUrl,
    required String? thumbnail,
    required String? audioFileUrl,
    required String? subtitleFileUrl,
    required int? newDurationSec,
    required bool isFreePreview,
  }) {
    String? orNull(String? v) => (v == null || v.trim().isEmpty) ? null : v;
    final desc = description.trim();
    return {
      "id": int.tryParse(original.partId ?? '') ?? original.partId,
      "shortId": shortId,
      "partNumber": partNumber,
      "title": title.trim(),
      if (fullRecordLoaded || desc.isNotEmpty) "description": desc,
      "coins": coins,
      "videoUrl": videoUrl.trim(),
      // An unchanged "no thumbnail" keeps the stored value (null or empty).
      "thumbnail":
          (orNull(thumbnail) == null && orNull(original.thumbnail) == null)
              ? original.thumbnail
              : thumbnail,
      if (fullRecordLoaded || orNull(audioFileUrl) != null)
        "audioFileUrl": orNull(audioFileUrl) == null &&
                orNull(original.audioFileUrl) == null
            ? original.audioFileUrl
            : audioFileUrl,
      if (fullRecordLoaded || orNull(subtitleFileUrl) != null)
        "subtitleFileUrl": orNull(subtitleFileUrl) == null &&
                orNull(original.subtitleFileUrl) == null
            ? original.subtitleFileUrl
            : subtitleFileUrl,
      if ((newDurationSec ?? original.durationSec) != null)
        "durationSec": newDurationSec ?? original.durationSec,
      "isFreePreview": isFreePreview,
      if (original.views != null) "views": original.views,
      if (original.likes != null) "likes": original.likes,
    };
  }

  /// Validation of the editable fields; null when valid.
  @visibleForTesting
  static String? validate({
    required String title,
    required String partNumber,
    required String coins,
    required String videoUrl,
    required List<int> otherPartNumbers,
    required int totalParts,
  }) {
    if (title.trim().isEmpty) return "Please enter the episode title.";
    final number = int.tryParse(partNumber.trim());
    if (number == null || number < 1) {
      return "Please enter a valid episode number.";
    }
    if (totalParts > 0 && number > totalParts) {
      return "Episode number cannot be more than the series' $totalParts episodes.";
    }
    if (otherPartNumbers.contains(number)) {
      return "Episode $number already exists. Choose another number.";
    }
    // Decimal prices are valid (e.g. 0.1); whole numbers stay integers.
    if (AddShortMaster.parsePrice(coins) == null) {
      return "Please enter a valid coin price.";
    }
    if (videoUrl.trim().isEmpty) return "The episode needs a video.";
    return null;
  }

  @override
  State<EditShortPartDialog> createState() => _EditShortPartDialogState();
}

class _EditShortPartDialogState extends State<EditShortPartDialog> {
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _partNumberCtrl = TextEditingController();
  final _coinsCtrl = TextEditingController();

  /// The episode as loaded (full record when available).
  late ShortPartModel _original = widget.part;
  bool _isLoadingRecord = true;
  bool _fullRecordLoaded = false;

  String _videoUrl = '';
  String? _thumbnailUrl;
  String? _audioUrl;
  String? _subtitleUrl;
  bool _isFreePreview = false;
  int? _newDurationSec;

  bool _isThumbnailUploading = false;
  bool _isAudioUploading = false;
  bool _isSubtitleUploading = false;
  bool _isSaving = false;
  String? _saveError;

  /// Multipart task of a replacement video (web), if one was started.
  String? _videoTaskId;
  String? _pendingVideoName;
  ShortProvider? _shortProvider;

  String? _initialSignature;

  bool get _isMobile => ResponsiveWidget.isMobile(context);

  @override
  void initState() {
    super.initState();
    _fill(widget.part);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Don't show an error left over from another part's upload.
      context.read<ShortProvider>().clearVideoUploadError();
      _loadFullRecord();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shortProvider ??= context.read<ShortProvider>();
  }

  void _fill(ShortPartModel p) {
    String? clean(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();
    _titleCtrl.text = p.title ?? '';
    _descriptionCtrl.text = p.description ?? '';
    _partNumberCtrl.text = p.partNumber?.toString() ?? '';
    _coinsCtrl.text = p.coins?.toString() ?? '';
    _videoUrl = p.videoUrl ?? '';
    _thumbnailUrl = clean(p.thumbnail);
    _audioUrl = clean(p.audioFileUrl);
    _subtitleUrl = clean(p.subtitleFileUrl);
    _isFreePreview = p.freePreviewFlag;
    _initialSignature = _signature();
  }

  String _signature() => jsonEncode([
        _titleCtrl.text.trim(),
        _descriptionCtrl.text.trim(),
        _partNumberCtrl.text.trim(),
        _coinsCtrl.text.trim(),
        _videoUrl,
        _thumbnailUrl,
        _audioUrl,
        _subtitleUrl,
        _isFreePreview,
      ]);

  bool get _hasChanges => _signature() != _initialSignature;

  /// Loads the full part record; values typed meanwhile are kept.
  Future<void> _loadFullRecord() async {
    final partId = widget.part.partId;
    if (partId == null) {
      setState(() => _isLoadingRecord = false);
      return;
    }
    setState(() => _isLoadingRecord = true);
    final full = await context.read<ShortProvider>().fetchShortPartById(partId);
    if (!mounted) return;
    setState(() {
      _isLoadingRecord = false;
      if (full == null) return;
      _fullRecordLoaded = true;
      final untouched = !_hasChanges;
      // Fields the list lacks come from the record; the rest stays as listed
      // when the record omits them.
      _original = ShortPartModel(
        partId: full.partId ?? widget.part.partId,
        partNumber: full.partNumber ?? widget.part.partNumber,
        title: full.title ?? widget.part.title,
        coins: full.coins ?? widget.part.coins,
        videoUrl: full.videoUrl ?? widget.part.videoUrl,
        thumbnail: full.thumbnail ?? widget.part.thumbnail,
        durationSec: full.durationSec ?? widget.part.durationSec,
        views: full.views ?? widget.part.views,
        likes: full.likes ?? widget.part.likes,
        isFreePreview: full.isFreePreview ??
            full.freePreview ??
            widget.part.isFreePreview ??
            widget.part.freePreview,
        description: full.description,
        audioFileUrl: full.audioFileUrl,
        subtitleFileUrl: full.subtitleFileUrl,
        shortId: full.shortId,
      );
      if (untouched) {
        _fill(_original);
      } else {
        // Only fill what the user could not have entered yet.
        if (_descriptionCtrl.text.trim().isEmpty) {
          _descriptionCtrl.text = _original.description ?? '';
        }
        _audioUrl ??= _original.audioFileUrl;
        _subtitleUrl ??= _original.subtitleFileUrl;
      }
    });
  }

  @override
  void dispose() {
    // A replacement that never finished must not keep uploading for a part
    // this dialog can no longer update.
    final taskId = _videoTaskId;
    final provider = _shortProvider;
    if (taskId != null &&
        provider != null &&
        provider.isPartUploadPending(taskId)) {
      provider.abortPartMultipartUpload(taskId);
    }
    for (final c in [
      _titleCtrl,
      _descriptionCtrl,
      _partNumberCtrl,
      _coinsCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _isReplacementPending(ShortProvider provider) =>
      _videoTaskId != null && provider.isPartUploadPending(_videoTaskId!);

  bool _isBusy(ShortProvider provider) =>
      _isSaving ||
      _isThumbnailUploading ||
      _isAudioUploading ||
      _isSubtitleUploading ||
      provider.isMovieUploading ||
      _isReplacementPending(provider);

  // ---------------------------------------------------------------------------
  // Video (multipart, same as Add Content)
  // ---------------------------------------------------------------------------

  Future<void> _pickPartVideo(ShortProvider provider) async {
    if (provider.isMovieUploading || _isSaving) return;
    if (kIsWeb) {
      await _pickPartVideoMultipart(provider);
      return;
    }
    _handleVideoResult(await provider.uploadVideo(false));
  }

  Future<void> _pickPartVideoMultipart(ShortProvider provider) async {
    if (_isReplacementPending(provider)) {
      CustomToast.show(
        context,
        "A video is still uploading. Cancel it before choosing another.",
        isSuccess: false,
      );
      return;
    }
    final input = html.FileUploadInputElement()..accept = 'video/*';
    input.click();
    await input.onChange.first;
    final file = input.files?.isNotEmpty == true ? input.files!.first : null;
    if (file == null || !mounted) return;

    final contentId = widget.shortId.toString();
    final validationError = S3MultipartUploadTask.validateFile(file, contentId);
    if (validationError != null) {
      CustomToast.show(context, validationError, isSuccess: false);
      return;
    }

    // Unique per episode and per attempt: other episodes' uploads and an
    // earlier attempt for this one are never touched.
    final taskId = 'short_${widget.shortId}_part_${widget.part.partId}_'
        '${DateTime.now().millisecondsSinceEpoch}';
    int? duration;
    ShortProvider.readVideoDurationSeconds(file).then((d) => duration = d);
    setState(() {
      _videoTaskId = taskId;
      _pendingVideoName = file.name;
      _saveError = null;
    });

    await provider.startPartMultipartUpload(
      file: file,
      contentId: contentId,
      taskId: taskId,
      onCompleted: (url) {
        if (!mounted || _videoTaskId != taskId) return;
        _handleVideoResult(
            PartVideoUploadResult.success(url, durationSec: duration));
      },
    );
  }

  Future<void> _retryPartVideo(ShortProvider provider) async {
    if (provider.isMovieUploading) return;
    _handleVideoResult(await provider.retryVideoUpload());
  }

  void _handleVideoResult(PartVideoUploadResult result) {
    if (!mounted || result.isCancelled) return;
    if (result.isSuccess) {
      setState(() {
        _videoUrl = result.url!;
        _newDurationSec = result.durationSec;
      });
      CustomToast.show(
        context,
        "Video uploaded. Click Save Changes to apply it.",
        isSuccess: true,
      );
    } else {
      CustomToast.show(
        context,
        "${result.errorMessage ?? 'Video upload failed.'} "
        "The previous video was kept.",
        isSuccess: false,
      );
    }
  }

  void _playVideo(String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: SecureContentPage(
            contentId: widget.shortId.toString(),
            contentUrl: url,
            contentType: secureContentType('SHORT_FILM'),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Thumbnail (same image upload as Add Content)
  // ---------------------------------------------------------------------------

  Future<({Uint8List bytes, String name})?> _pickImageFile() async {
    if (kIsWeb) {
      final input = html.FileUploadInputElement()..accept = 'image/*';
      input.click();
      await input.onChange.first;
      final file = input.files?.isNotEmpty == true ? input.files!.first : null;
      if (file == null) return null;
      final reader = html.FileReader()..readAsArrayBuffer(file);
      await reader.onLoad.first;
      return (
        bytes: Uint8List.fromList((reader.result as List).cast<int>()),
        name: file.name,
      );
    }
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return null;
    return (bytes: await file.readAsBytes(), name: file.name);
  }

  Future<void> _pickThumbnail() async {
    if (_isThumbnailUploading || _isSaving) return;
    try {
      final picked = await _pickImageFile();
      if (picked == null || !mounted) return;
      final validation = await ImageValidationService.validateBytes(
        bytes: picked.bytes,
        fileName: picked.name,
        sizeInBytes: picked.bytes.lengthInBytes,
        type: ImageValidationType.thumbnail,
      );
      if (!mounted) return;
      if (!validation.isValid) {
        CustomToast.show(context, validation.message ?? "Invalid image",
            isSuccess: false);
        return;
      }
      setState(() => _isThumbnailUploading = true);
      final request =
          http.MultipartRequest('POST', Uri.parse(ApiConstant.uploadContentImg))
            ..files.add(http.MultipartFile.fromBytes('file', picked.bytes,
                filename: uniqueUploadFileName(picked.name)));
      final response = await request.send();
      final body = await response.stream.bytesToString();
      String? url;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        url = ContentImageUploadResponse.fromJson(jsonDecode(body))
            .data
            ?.fileUrl
            ?.trim();
      }
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        throw Exception('Thumbnail URL not received');
      }
      final previous = _thumbnailUrl;
      if (previous != null) NetworkImage(previous).evict();
      setState(() => _thumbnailUrl = url);
      CustomToast.show(
          context, "Thumbnail uploaded. Click Save Changes to apply it.",
          isSuccess: true);
    } catch (e) {
      debugPrint("Thumbnail upload failed: $e");
      if (mounted) {
        CustomToast.show(context,
            "Unable to upload the thumbnail. The previous thumbnail was kept.",
            isSuccess: false);
      }
    } finally {
      if (mounted) setState(() => _isThumbnailUploading = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Audio / subtitle (same endpoints as Add Content)
  // ---------------------------------------------------------------------------

  Future<void> _pickMediaFile(ShortMediaKind kind) async {
    final isAudio = kind == ShortMediaKind.audio;
    if (_isSaving || (isAudio ? _isAudioUploading : _isSubtitleUploading)) {
      return;
    }
    final provider = context.read<ShortProvider>();
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: isAudio
            ? ShortProvider.shortAudioExtensions
            : ShortProvider.shortSubtitleExtensions,
        withData: true,
      );
      final file = picked?.files.single;
      if (file == null || !mounted) return;
      if (file.bytes == null) {
        CustomToast.show(context, "Unable to read the selected file.",
            isSuccess: false);
        return;
      }
      setState(() =>
          isAudio ? _isAudioUploading = true : _isSubtitleUploading = true);
      final result = await provider.uploadShortMediaFile(
          bytes: file.bytes!, fileName: file.name, kind: kind);
      if (!mounted) return;
      setState(() {
        if (result.isSuccess) {
          isAudio ? _audioUrl = result.url : _subtitleUrl = result.url;
        }
      });
      CustomToast.show(
        context,
        result.isSuccess
            ? "${isAudio ? 'Audio' : 'Subtitle'} uploaded. Click Save Changes to apply it."
            : "${result.error} The previous file was kept.",
        isSuccess: result.isSuccess,
      );
    } catch (e) {
      debugPrint("Short part ${kind.name} upload failed: $e");
      if (mounted) {
        CustomToast.show(
            context, "Unable to upload the file. The previous file was kept.",
            isSuccess: false);
      }
    } finally {
      if (mounted) {
        setState(() =>
            isAudio ? _isAudioUploading = false : _isSubtitleUploading = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Save (existing Update Short Part API)
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    if (_isSaving) return; // a second click in the same frame
    final provider = context.read<ShortProvider>();
    if (_isReplacementPending(provider) || provider.isMovieUploading) {
      CustomToast.show(
        context,
        "Please wait for the new video to finish uploading (or cancel it) before saving.",
        isSuccess: false,
      );
      return;
    }
    if (_isThumbnailUploading || _isAudioUploading || _isSubtitleUploading) {
      CustomToast.show(context, "Please wait for the file upload to finish.",
          isSuccess: false);
      return;
    }
    final error = EditShortPartDialog.validate(
      title: _titleCtrl.text,
      partNumber: _partNumberCtrl.text,
      coins: _coinsCtrl.text,
      videoUrl: _videoUrl,
      otherPartNumbers: widget.otherPartNumbers,
      totalParts: widget.totalParts,
    );
    if (error != null) {
      CustomToast.show(context, error, isSuccess: false);
      return;
    }
    final partId = widget.part.partId;
    if (partId == null) {
      CustomToast.show(context, "This episode has no ID and cannot be updated.",
          isSuccess: false);
      return;
    }

    final body = EditShortPartDialog.buildUpdateBody(
      original: _original,
      shortId: widget.shortId,
      fullRecordLoaded: _fullRecordLoaded,
      title: _titleCtrl.text,
      description: _descriptionCtrl.text,
      partNumber: int.parse(_partNumberCtrl.text.trim()),
      // Exact value: "0.1" -> 0.1, "5" -> 5 (int, sent as before).
      coins: AddShortMaster.parsePrice(_coinsCtrl.text)!,
      videoUrl: _videoUrl,
      thumbnail: _thumbnailUrl,
      audioFileUrl: _audioUrl,
      subtitleFileUrl: _subtitleUrl,
      newDurationSec: _newDurationSec,
      isFreePreview: _isFreePreview,
    );

    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    final result = await provider.updateShortPartWithResult(body, partId);
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (result.isSuccess) {
      CustomToast.show(context, result.message, isSuccess: true);
      Navigator.pop(context, true);
      return;
    }
    // Everything (including an uploaded replacement video) stays in the
    // form, so Save can be retried without uploading again.
    setState(() => _saveError = result.message);
    CustomToast.show(context, result.message, isSuccess: false);
  }

  Future<void> _close() async {
    if (_isSaving) return;
    final provider = context.read<ShortProvider>();
    if (!_hasChanges && !_isReplacementPending(provider)) {
      Navigator.pop(context);
      return;
    }
    final theme = Theme.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.cardColor,
        title: Text("Discard changes?",
            style: TextStyle(color: theme.canvasColor)),
        content: Text(
          _isReplacementPending(provider)
              ? "The video upload will be cancelled and your changes to this episode will be lost."
              : "Your unsaved changes to this episode will be lost.",
          style: TextStyle(color: theme.canvasColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Keep editing"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Discard", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ShortProvider>();
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: _isMobile ? width * 0.95 : (width * 0.5).clamp(560.0, 900.0),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height - 80,
          ),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _header(theme),
              if (_isLoadingRecord)
                LinearProgressIndicator(
                    minHeight: 2, color: theme.primaryColor),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(_isMobile ? 14 : 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!_isLoadingRecord && !_fullRecordLoaded)
                        _notice(
                          theme,
                          "The episode's description, audio and subtitle could not be loaded. "
                          "They are left unchanged unless you set them here.",
                          onRetry: _loadFullRecord,
                        ),
                      _detailsSection(theme),
                      const SizedBox(height: 16),
                      _videoSection(theme, provider),
                      const SizedBox(height: 16),
                      _mediaSection(theme),
                      const SizedBox(height: 16),
                      _settingsSection(theme),
                      if (_saveError != null) ...[
                        const SizedBox(height: 12),
                        _notice(theme,
                            "$_saveError Your changes are kept; click Save Changes to try again.",
                            isError: true),
                      ],
                    ],
                  ),
                ),
              ),
              _footer(theme, provider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) {
    final number = widget.part.partNumber;
    return Stack(
      children: [
        Container(
          padding: EdgeInsets.all(_isMobile ? 14 : 24),
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.canvasColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Text(
                "Edit Episode",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.primaryColor,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                number == null ? "Episode details" : "Episode $number",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: _isMobile ? 16 : 20,
                  fontWeight: FontWeight.w600,
                  color: theme.canvasColor,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 5,
          left: 5,
          child: IconButton(
            tooltip: "Close",
            onPressed: _isSaving ? null : _close,
            style: IconButton.styleFrom(
              backgroundColor:
                  theme.scaffoldBackgroundColor.withValues(alpha: 0.35),
              foregroundColor: theme.canvasColor,
            ),
            icon: const Icon(Icons.close, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _twoColumns(List<Widget> children) {
    if (_isMobile) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: children[0]),
        const SizedBox(width: 16),
        Expanded(child: children[1]),
      ],
    );
  }

  Widget _detailsSection(ThemeData theme) => UploadFormHelpers.buildSectionCard(
        "Episode Information",
        [
          CustomTextField(
            controller: _titleCtrl,
            hintText: "Enter episode title",
            label: "Episode Title",
            textInputType: TextInputType.text,
            showRequiredAsterisk: true,
            isValidator: false,
            onValueChange: (_) => setState(() {}),
          ),
          CustomTextField(
            controller: _descriptionCtrl,
            hintText: "Enter episode description",
            label: "Description",
            maxLine: 4,
            textInputType: TextInputType.multiline,
            isValidator: false,
            onValueChange: (_) => setState(() {}),
          ),
          _twoColumns([
            CustomTextField(
              controller: _partNumberCtrl,
              hintText: "e.g. 1",
              label: "Episode Number",
              textInputType: TextInputType.number,
              showRequiredAsterisk: true,
              isValidator: false,
              onValueChange: (_) => setState(() {}),
            ),
            CustomTextField(
              controller: _coinsCtrl,
              hintText: "e.g. 1",
              label: "Coins",
              textInputType: TextInputType.number,
              showRequiredAsterisk: true,
              isValidator: false,
              onValueChange: (_) => setState(() {}),
            ),
          ]),
        ],
        theme,
      );

  Widget _videoSection(ThemeData theme, ShortProvider provider) {
    final hasVideo = _videoUrl.trim().isNotEmpty;
    final replaced = hasVideo && _videoUrl != (_original.videoUrl ?? '');
    final pending = _isReplacementPending(provider);
    final info = _videoTaskId == null
        ? null
        : provider.getPartProgressInfo(_videoTaskId!);
    final duration = _newDurationSec ?? _original.durationSec;
    return UploadFormHelpers.buildSectionCard(
      "Episode Video",
      [
        _fileRow(
          theme,
          key: const Key('editPartVideo'),
          icon: Icons.movie_outlined,
          title: hasVideo
              ? (replaced ? "New video (not saved yet)" : "Current video")
              : "No video",
          subtitle: hasVideo
              ? [
                  _fileName(_videoUrl),
                  if (duration != null && duration > 0)
                    "Duration ${_formatDuration(duration)}",
                ].join(' · ')
              : "Upload the episode video",
          ok: hasVideo,
          actions: [
            if (hasVideo)
              TextButton.icon(
                onPressed: () => _playVideo(_videoUrl),
                icon: const Icon(Icons.play_circle_outline, size: 18),
                label: const Text("View"),
              ),
            TextButton.icon(
              key: const Key('editPartReplaceVideo'),
              onPressed: pending || provider.isMovieUploading || _isSaving
                  ? null
                  : () => _pickPartVideo(provider),
              icon: const Icon(Icons.upload_file, size: 18),
              label: Text(hasVideo ? "Replace Video" : "Upload Video"),
            ),
          ],
        ),
        if (provider.isMovieUploading) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
              value: provider.movieUploadProgress, color: theme.primaryColor),
        ],
        if (!provider.isMovieUploading && provider.videoUploadError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    "${provider.videoUploadError} The previous video was kept.",
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
                if (provider.canRetryVideoUpload)
                  TextButton(
                    onPressed: () => _retryPartVideo(provider),
                    child: const Text("Retry"),
                  ),
              ],
            ),
          ),
        if (info != null) ...[
          const SizedBox(height: 10),
          if (_pendingVideoName != null && pending)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                "Uploading $_pendingVideoName. The current video is kept until it finishes.",
                style: TextStyle(fontSize: 12, color: theme.canvasColor),
              ),
            ),
          MultipartUploadProgressWidget(
            info: info,
            onPause: () => provider.pausePartMultipartUpload(_videoTaskId!),
            onResume: () => provider.resumePartMultipartUpload(_videoTaskId!),
            onRetry: () => provider.retryPartMultipartUpload(_videoTaskId!),
            onAbort: () => provider.abortPartMultipartUpload(_videoTaskId!,
                context: context),
          ),
        ],
      ],
      theme,
    );
  }

  Widget _mediaSection(ThemeData theme) => UploadFormHelpers.buildSectionCard(
        "Thumbnail, Audio & Subtitle",
        [
          _thumbnailTile(theme),
          const SizedBox(height: 6),
          Text(
            ImageValidationService.guidelineFor(ImageValidationType.thumbnail),
            style: TextStyle(
              fontSize: 12,
              color: theme.canvasColor.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 16),
          _fileRow(
            theme,
            key: const Key('editPartAudio'),
            icon: Icons.audiotrack_outlined,
            title: "Audio File",
            subtitle: _isAudioUploading
                ? "Uploading..."
                : (_audioUrl == null ? "No audio file" : _fileName(_audioUrl!)),
            ok: _audioUrl != null,
            busy: _isAudioUploading,
            actions: [
              TextButton(
                onPressed: _isSaving
                    ? null
                    : () => _pickMediaFile(ShortMediaKind.audio),
                child: Text(_audioUrl == null ? "Upload" : "Replace"),
              ),
              if (_audioUrl != null)
                IconButton(
                  tooltip: "Remove audio",
                  onPressed:
                      _isSaving ? null : () => setState(() => _audioUrl = null),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _fileRow(
            theme,
            key: const Key('editPartSubtitle'),
            icon: Icons.subtitles_outlined,
            title: "Subtitle File",
            subtitle: _isSubtitleUploading
                ? "Uploading..."
                : (_subtitleUrl == null
                    ? "No subtitle file"
                    : _fileName(_subtitleUrl!)),
            ok: _subtitleUrl != null,
            busy: _isSubtitleUploading,
            actions: [
              TextButton(
                onPressed: _isSaving
                    ? null
                    : () => _pickMediaFile(ShortMediaKind.subtitle),
                child: Text(_subtitleUrl == null ? "Upload" : "Replace"),
              ),
              if (_subtitleUrl != null)
                IconButton(
                  tooltip: "Remove subtitle",
                  onPressed: _isSaving
                      ? null
                      : () => setState(() => _subtitleUrl = null),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
            ],
          ),
        ],
        theme,
      );

  Widget _thumbnailTile(ThemeData theme) {
    final url = _thumbnailUrl;
    return Container(
      key: const Key('editPartThumbnail'),
      height: url == null ? 96 : 170,
      width: double.infinity,
      decoration: BoxDecoration(
        color: url == null
            ? theme.primaryColor.withValues(alpha: 0.08)
            : Colors.green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: url == null
              ? theme.primaryColor.withValues(alpha: 0.3)
              : Colors.green.withValues(alpha: 0.4),
        ),
      ),
      child: _isThumbnailUploading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: theme.primaryColor),
                  const SizedBox(height: 10),
                  Text("Uploading thumbnail...",
                      style: TextStyle(color: theme.primaryColor)),
                ],
              ),
            )
          : url == null
              ? InkWell(
                  onTap: _isSaving ? null : _pickThumbnail,
                  borderRadius: BorderRadius.circular(12),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_upload_outlined,
                            color: theme.primaryColor),
                        const SizedBox(width: 12),
                        Text(
                          "Upload Thumbnail",
                          style: TextStyle(
                            color: theme.primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Center(
                          child: Icon(Icons.broken_image_outlined,
                              color: theme.primaryColor),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: _isSaving ? null : _pickThumbnail,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text("Replace"),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.primaryColor,
                              foregroundColor: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: "Remove thumbnail",
                            onPressed: _isSaving
                                ? null
                                : () => setState(() => _thumbnailUrl = null),
                            style: IconButton.styleFrom(
                                backgroundColor: Colors.red),
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.white, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _settingsSection(ThemeData theme) =>
      UploadFormHelpers.buildSectionCard(
        "Settings",
        [
          UploadFormHelpers.buildModernToggleRow(
            "Free Preview",
            "Viewers can watch this episode without paying",
            _isFreePreview,
            (value) {
              if (!_isSaving) setState(() => _isFreePreview = value);
            },
            theme,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              _stat(theme, Icons.visibility_outlined, "Views",
                  '${_original.views ?? 0}'),
              _stat(theme, Icons.favorite_border, "Likes",
                  '${_original.likes ?? 0}'),
              _stat(theme, Icons.video_library_outlined, "Series ID",
                  '${widget.shortId}'),
            ],
          ),
        ],
        theme,
      );

  Widget _stat(ThemeData theme, IconData icon, String label, String value) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 16, color: theme.canvasColor.withValues(alpha: 0.65)),
          const SizedBox(width: 6),
          Text("$label: ",
              style: TextStyle(
                  fontSize: 13,
                  color: theme.canvasColor.withValues(alpha: 0.65))),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.canvasColor)),
        ],
      );

  Widget _fileRow(
    ThemeData theme, {
    Key? key,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool ok,
    bool busy = false,
    required List<Widget> actions,
  }) {
    final details = Row(
      children: [
        Icon(icon, color: ok ? Colors.green : theme.primaryColor),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      color: theme.canvasColor, fontWeight: FontWeight.w600)),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.canvasColor.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
        if (busy)
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: theme.primaryColor),
          ),
      ],
    );
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color:
                ok ? Colors.green.withValues(alpha: 0.4) : theme.dividerColor),
      ),
      child: _isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                details,
                if (!busy) Wrap(children: actions),
              ],
            )
          : Row(
              children: [
                Expanded(child: details),
                if (!busy) ...actions,
              ],
            ),
    );
  }

  Widget _notice(ThemeData theme, String text,
      {VoidCallback? onRetry, bool isError = false}) {
    final color = isError ? Colors.red : Colors.orange;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(isError ? Icons.error_outline : Icons.warning_amber_rounded,
              color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(color: theme.canvasColor, fontSize: 13)),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text("Retry")),
        ],
      ),
    );
  }

  Widget _footer(ThemeData theme, ShortProvider provider) {
    final busy = _isBusy(provider);
    return Container(
      padding: EdgeInsets.all(_isMobile ? 14 : 24),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _isSaving ? null : _close,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                side: BorderSide(color: theme.primaryColor),
                foregroundColor: theme.primaryColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text("Cancel"),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              key: const Key('editPartSave'),
              // Disabled only while saving, uploading or loading the record.
              onPressed: busy || _isLoadingRecord ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text("Save Changes"),
            ),
          ),
        ],
      ),
    );
  }

  static String _fileName(String url) {
    final segments = Uri.tryParse(url)?.pathSegments ?? const [];
    return segments.isNotEmpty && segments.last.isNotEmpty
        ? Uri.decodeComponent(segments.last)
        : url;
  }

  static String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
