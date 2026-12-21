import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:media_house/app/provider/shorts_provider.dart';
import 'package:media_house/app/widget/custom_textfield.dart';
import 'package:provider/provider.dart';
import 'package:universal_html/html.dart' as html;

import '../../../../../data/models/response/content_image_upload_response.dart';
import '../../../../../data/models/response/short_detail_response.dart';
import '../../../../core/constant/api_constant.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/utils/image_validation_service.dart';
import '../../../../core/utils/sharepreferences.dart';
import 'package:media_house/device/utils/ResponsiveWidget.dart';
import '../../uploadContent_page/component/upload_form_helpers.dart';
import '../../uploadContent_page/upload_video.dart'
    show genres, rentalDurations;

/// Add Mini Series (Short Master), laid out like Upload Movie / Upload
/// Series: a stepped dialog with section cards, a progress bar and a
/// Previous / Next / Submit footer. The request sent to the existing Add
/// Short Master API is unchanged (see [AddShortMaster.buildRequestBody]).
class AddShortMaster {
  static void show(BuildContext rootContext) {
    final theme = Theme.of(rootContext);
    showDialog<bool>(
      context: rootContext,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        backgroundColor: theme.cardColor,
        child: SizedBox(
          width: ResponsiveWidget.isMobile(dialogContext)
              ? MediaQuery.sizeOf(dialogContext).width * 0.8
              : (MediaQuery.sizeOf(dialogContext).width * 0.5)
                  .clamp(560.0, 900.0),
          child: const AddMiniSeriesForm(),
        ),
      ),
    );
  }

  static const priceFormatMessage =
      "Enter the price per episode as a number (e.g. 1 or 1.5)";

  /// Price per episode from the form: whole numbers stay `int` (the request
  /// is unchanged for them), decimals become `double`. Null when the text is
  /// not a number or is negative.
  static num? parsePrice(String text) {
    final value = double.tryParse(text.trim());
    if (value == null || value.isNaN || value.isInfinite || value < 0) {
      return null;
    }
    return value == value.truncateToDouble() ? value.toInt() : value;
  }

  /// The Add Short Master request body. Field names, types and fixed values
  /// are exactly those the API has always received from this form.
  @visibleForTesting
  static Map<String, dynamic> buildRequestBody({
    required String title,
    required String description,
    required String category,
    required String creatorName,
    required String? posterUrl,
    required List<String> languages,
    Map<String, String> languageFiles = const {},
    required int totalParts,
    required num coinsPerPart,
    required String rentalDuration,
    required bool isTrending,
    required List<Map<String, String>> crew,
    required int? mediaHouseId,
    required DateTime now,
  }) {
    final nowIso = now.toUtc().toIso8601String();
    return {
      "approvalStatus": "PENDING",
      "approvedDateTime": nowIso,
      "category": category.trim(),
      "coinsPerPart": coinsPerPart,
      "creatorName": creatorName.trim(),
      "crewList": crew
          .map((member) => member["name"] ?? "")
          .where((name) => name.trim().isNotEmpty)
          .toList(),
      "description": description.trim(),
      "isTrending": isTrending,
      // fileUrl: the language's uploaded audio file, "" when none (as before).
      "languageList": languages
          .map((language) =>
              {"fileUrl": languageFiles[language] ?? "", "language": language})
          .toList(),
      "likeCount": 0,
      "mediaHouseId": mediaHouseId,
      "posterUrl": posterUrl,
      "rentlDuration": rentalDuration.trim(),
      "title": title.trim(),
      "totalParts": totalParts,
      "uploadDateTime": nowIso,
      "viewCount": 0,
    };
  }

  /// The existing Update Short Master request (PUT /api/shortsMaster/{id},
  /// ShortMasterRequestDto). Editable fields come from the form; system
  /// fields (counts, approval status/dates, production house) are sent back
  /// exactly as loaded and left out when the API did not return them, so
  /// they are never overwritten with defaults or null.
  @visibleForTesting
  static Map<String, dynamic> buildUpdateRequestBody({
    required ShortDetailModel existing,
    required String title,
    required String description,
    required String category,
    required String creatorName,
    required String? posterUrl,
    required List<String> languages,
    required Map<String, String> languageFiles,
    required int totalParts,
    required num coinsPerPart,
    required String rentalDuration,
    required bool isTrending,
    required List<Map<String, String>> crew,
    required int? mediaHouseId,
  }) {
    final crewNames = crew
        .map((member) => (member["name"] ?? "").trim())
        .where((name) => name.isNotEmpty)
        .toList();
    // A field the series never had and the user left empty is not sent, so
    // an unknown stored value is not overwritten with "" or null.
    bool keep(String? value, String? original) =>
        (value ?? '').trim().isNotEmpty || (original ?? '').trim().isNotEmpty;
    // Exactly the ShortMasterRequestDto fields: the series ID goes in the
    // URL path (PUT /api/shortsMaster/{id}), not in the body.
    return {
      "title": title.trim(),
      if (keep(description, existing.description))
        "description": description.trim(),
      if (keep(category, existing.category)) "category": category.trim(),
      if (keep(creatorName, existing.creatorName))
        "creatorName": creatorName.trim(),
      if (keep(posterUrl, existing.poster)) "posterUrl": posterUrl,
      "languageList": [
        for (final language in languages)
          {"fileUrl": languageFiles[language] ?? "", "language": language}
      ],
      "totalParts": totalParts,
      "coinsPerPart": coinsPerPart,
      if (keep(rentalDuration, existing.rentlDuration))
        "rentlDuration": rentalDuration.trim(),
      "isTrending": isTrending,
      // Unknown stored crew names (not returned by the API) are not
      // overwritten with an empty list.
      if (existing.crewList != null || crewNames.isNotEmpty)
        "crewList": crewNames,
      if (existing.likeCount != null) "likeCount": existing.likeCount,
      if (existing.viewCount != null) "viewCount": existing.viewCount,
      "mediaHouseId": existing.mediaHouseId ?? mediaHouseId,
      if (existing.approvalStatus != null)
        "approvalStatus": existing.approvalStatus,
      if (existing.approvedDateTime != null)
        "approvedDateTime": existing.approvedDateTime,
      if (existing.uploadDateTime != null)
        "uploadDateTime": existing.uploadDateTime,
    };
  }
}

class AddMiniSeriesForm extends StatefulWidget {
  const AddMiniSeriesForm({super.key, this.initialPage = 0, this.existing});

  /// When set, the form edits this Mini Series (prefilled, saved through the
  /// existing Update Short Master API) instead of creating one.
  final ShortDetailModel? existing;

  /// Step shown first; only tests start past step 1 (layout checks).
  @visibleForTesting
  final int initialPage;

  @override
  State<AddMiniSeriesForm> createState() => _AddMiniSeriesFormState();
}

class _AddMiniSeriesFormState extends State<AddMiniSeriesForm> {
  /// Same order as Add / Edit Content: languages first, then their files,
  /// then the series details.
  static const _stepTitles = [
    "Select Languages",
    "Language-wise Files",
    "Basic Information",
    "Mini Series Configuration",
    "Cast & Crew",
    "Review & Save",
  ];
  static const _stepLanguages = 0;
  static const _stepLanguageFiles = 1;
  static const _stepBasic = 2;
  static const _stepConfig = 3;
  static const _stepCastCrew = 4;
  static const _otherCategory = 'Other';

  late final _pageController = PageController(initialPage: widget.initialPage);
  late int _currentPage = widget.initialPage;
  int get _totalSteps => _stepTitles.length;
  int get _lastPageIndex => _totalSteps - 1;

  // Form fields (mapped 1:1 to the request in AddShortMaster.buildRequestBody).
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _creatorCtrl = TextEditingController();
  final _customCategoryCtrl = TextEditingController();
  final _partsCtrl = TextEditingController();
  final _coinsCtrl = TextEditingController();
  String? _category;
  String? _rentalDuration;
  bool _isTrending = false;
  final List<String> _selectedLanguages = [];
  final _otherLanguageCtrl = TextEditingController();

  // Poster.
  Uint8List? _posterPreview;
  String? _posterUrl;
  bool _isPosterUploading = false;

  // Cast & crew (cast is saved through the cast API after the create;
  // crew names also go in the request's crewList, as before).
  final _castNameCtrl = TextEditingController();
  final _castRoleCtrl = TextEditingController();
  final _castDescriptionCtrl = TextEditingController();
  final _crewNameCtrl = TextEditingController();
  final _crewRoleCtrl = TextEditingController();
  Uint8List? _castPreview;
  String? _castImageUrl;
  bool _isCastImageUploading = false;
  Uint8List? _crewPreview;
  String? _crewImageUrl;
  bool _isCrewImageUploading = false;
  final List<Map<String, String>> _castList = [];
  final List<Map<String, String>> _crewList = [];

  bool _isSubmitting = false;

  /// Set once the series is created; a retry (e.g. after cast/crew save
  /// failed) then reuses it instead of creating a second series.
  int? _createdShortId;

  /// Backend success message from the create call, shown on completion.
  String? _createdMessage;

  bool get _isMobile => ResponsiveWidget.isMobile(context);

  // ---------------------------------------------------------------------------
  // Edit mode
  // ---------------------------------------------------------------------------

  ShortDetailModel? get _existing => widget.existing;
  bool get _isEdit => _existing != null;

  /// Language -> its language-specific (audio) file URL, kept from the saved
  /// languageList so editing other fields never drops it.
  final Map<String, String> _languageFiles = {};
  final Set<String> _languageFileUploading = {};

  /// Index of the cast/crew entry loaded into the draft fields for editing.
  int? _editingCastIndex;
  int? _editingCrewIndex;

  /// Stored cast records (by castId) the save compares against.
  Map<int, Map<String, String>> _loadedCast = {};

  /// False when the stored cast could not be loaded: then nothing is deleted.
  bool _castLoaded = false;
  bool _isCastLoading = false;
  String? _castLoadError;

  /// State the edit form opened with; leaving unchanged needs no prompt.
  String? _initialSignature;

  /// Edit: message shown inside the dialog, above the buttons. (A SnackBar
  /// is drawn on the page underneath this dialog and would not be seen.)
  String? _formMessage;

  bool _formMessageIsError = true;

  void _report(String message) => _snack(message);

  List<String> get _rentalItems {
    final current = _rentalDuration;
    return [
      ...rentalDurations,
      if (current != null &&
          current.isNotEmpty &&
          !rentalDurations.contains(current))
        current,
    ];
  }

  @override
  void initState() {
    super.initState();
    final existing = _existing;
    if (existing == null) return;
    _titleCtrl.text = existing.title ?? '';
    _descCtrl.text = existing.description ?? '';
    _creatorCtrl.text = existing.creatorName ?? '';
    final category = (existing.category ?? '').trim();
    if (category.isNotEmpty) {
      if (genres.contains(category)) {
        _category = category;
      } else {
        _category = _otherCategory;
        _customCategoryCtrl.text = category;
      }
    }
    final poster = existing.poster?.trim();
    _posterUrl = (poster == null || poster.isEmpty) ? null : poster;
    for (final item in existing.languageList ?? const <dynamic>[]) {
      final language = (item.language ?? '').trim();
      if (language.isEmpty || _selectedLanguages.contains(language)) continue;
      _selectedLanguages.add(language);
      final file = (item.fileUrl ?? '').trim();
      if (file.isNotEmpty) _languageFiles[language] = file;
    }
    _partsCtrl.text = existing.totalParts?.toString() ?? '';
    _coinsCtrl.text = existing.coinsPerPart?.toString() ?? '';
    final rental = (existing.rentlDuration ?? '').trim();
    _rentalDuration = rental.isEmpty ? null : rental;
    _isTrending = existing.trendingFlag;
    _initialSignature = _editSignature();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCast());
  }

  String _editSignature() => jsonEncode([
        _titleCtrl.text.trim(),
        _descCtrl.text.trim(),
        _categoryValue,
        _creatorCtrl.text.trim(),
        _posterUrl,
        _selectedLanguages,
        _languageFiles,
        _partsCtrl.text.trim(),
        _coinsCtrl.text.trim(),
        _rentalDuration,
        _isTrending,
        _castList,
        _crewList,
      ]);

  bool get _hasEditChanges =>
      _initialSignature != null && _editSignature() != _initialSignature;

  /// Loads the series' stored cast and crew into the form.
  Future<void> _loadCast() async {
    final id = _existing?.id;
    if (id == null || !mounted) return;
    setState(() {
      _isCastLoading = true;
      _castLoadError = null;
    });
    final records =
        await context.read<ShortProvider>().loadShortCastRecords(id);
    if (!mounted) return;
    setState(() {
      _isCastLoading = false;
      if (records == null) {
        _castLoaded = false;
        _castLoadError =
            "Existing cast and crew could not be loaded. New members can be added; nothing will be removed.";
        return;
      }
      final form = ShortProvider.mapShortCastRecords(records,
          crewNames: _existing?.crewList);
      _loadedCast = form.loaded;
      _castLoaded = true;
      _castList
        ..clear()
        ..addAll(form.casts);
      _crewList
        ..clear()
        ..addAll(form.crews);
      _initialSignature = _editSignature();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final c in [
      _titleCtrl,
      _descCtrl,
      _creatorCtrl,
      _customCategoryCtrl,
      _partsCtrl,
      _coinsCtrl,
      _otherLanguageCtrl,
      _castNameCtrl,
      _castRoleCtrl,
      _castDescriptionCtrl,
      _crewNameCtrl,
      _crewRoleCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Shows [message] inside the dialog, above the buttons (a page SnackBar
  /// would be drawn underneath this dialog and not be seen).
  void _snack(String message, {bool isError = true}) {
    if (mounted) {
      debugPrint("[Mini Series form] $message");
      setState(() {
        _formMessage = message;
        _formMessageIsError = isError;
      });
      return;
    }
    _pageSnack(message);
  }

  void _pageSnack(String message) {
    final messenger = globalMessengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ));
  }

  String get _categoryValue => _category == _otherCategory
      ? _customCategoryCtrl.text.trim()
      : (_category ?? '');

  bool get _hasCastDraft =>
      _castNameCtrl.text.trim().isNotEmpty ||
      _castRoleCtrl.text.trim().isNotEmpty ||
      _castDescriptionCtrl.text.trim().isNotEmpty ||
      _castImageUrl != null;

  bool get _hasCrewDraft =>
      _crewNameCtrl.text.trim().isNotEmpty ||
      _crewRoleCtrl.text.trim().isNotEmpty ||
      _crewImageUrl != null;

  bool get _hasUnsavedInput => _isEdit
      ? (_hasEditChanges || _hasCastDraft || _hasCrewDraft)
      : _titleCtrl.text.trim().isNotEmpty ||
          _descCtrl.text.trim().isNotEmpty ||
          _creatorCtrl.text.trim().isNotEmpty ||
          _category != null ||
          _posterUrl != null ||
          _selectedLanguages.isNotEmpty ||
          _partsCtrl.text.trim().isNotEmpty ||
          _coinsCtrl.text.trim().isNotEmpty ||
          _rentalDuration != null ||
          _castList.isNotEmpty ||
          _crewList.isNotEmpty ||
          _hasCastDraft ||
          _hasCrewDraft;

  // ---------------------------------------------------------------------------
  // Validation (same rules as before, checked per step and again on submit)
  // ---------------------------------------------------------------------------

  /// Add: the same rules as before. Edit: a field is required only when
  /// the series already had a value for it, so data saved before a rule
  /// existed (e.g. no rental duration) never blocks saving other changes,
  /// while a stored value cannot be cleared.
  String? _validateStep(int step) {
    final e = _existing;
    bool had(String? v) => (v ?? '').trim().isNotEmpty;
    bool required(String? stored) => e == null || had(stored);
    switch (step) {
      case _stepLanguages:
        final needed = e == null || (e.languageList?.isNotEmpty ?? false);
        if (needed && _selectedLanguages.isEmpty) {
          return "Select at least one language";
        }
        return null;
      case _stepLanguageFiles:
        if (_languageFileUploading.isNotEmpty) {
          return "Please wait for the language file upload";
        }
        return null;
      case _stepBasic:
        if (e == null) {
          if (_titleCtrl.text.trim().length < 3) {
            return "Title must be at least 3 characters";
          }
          if (_descCtrl.text.trim().length < 10) {
            return "Description must be at least 10 characters";
          }
          if (_categoryValue.isEmpty) return "Please select a category";
          if (_creatorCtrl.text.trim().isEmpty) {
            return "Creator name is required";
          }
        } else {
          if (_titleCtrl.text.trim().isEmpty) return "Title is required";
          if (had(e.description) && _descCtrl.text.trim().isEmpty) {
            return "Description cannot be empty";
          }
          if (had(e.category) && _categoryValue.isEmpty) {
            return "Please select a category";
          }
          if (had(e.creatorName) && _creatorCtrl.text.trim().isEmpty) {
            return "Creator name cannot be empty";
          }
        }
        if (_isPosterUploading) return "Please wait for the poster upload";
        if (required(e?.poster) && _posterUrl == null) {
          return "Poster image is required";
        }
        return null;
      case _stepConfig:
        final parts = int.tryParse(_partsCtrl.text.trim());
        if (parts == null) return "Enter a valid number of episodes";
        if (parts <= 0) {
          return e == null
              ? "Episodes must be greater than 0"
              : "Enter a valid number of episodes";
        }
        final created = e?.parts?.length ?? 0;
        if (parts < created) {
          return "Total episodes cannot be less than the $created episode${created == 1 ? '' : 's'} already added";
        }
        // Decimal prices are allowed (e.g. 1.5); only non-numbers are refused.
        if (AddShortMaster.parsePrice(_coinsCtrl.text) == null) {
          return AddShortMaster.priceFormatMessage;
        }
        if (required(e?.rentlDuration) && (_rentalDuration ?? '').isEmpty) {
          return "Rental duration is required";
        }
        return null;
      case _stepCastCrew:
        return _validateCastCrewStep();
    }
    return null; // Review
  }

  String? _validateCastCrewStep() {
    if (_isCastImageUploading || _isCrewImageUploading) {
      return "Please wait for the image upload";
    }
    if (_hasCastDraft) {
      return _editingCastIndex != null
          ? "Update or cancel the cast member being edited"
          : "Add or clear the current cast draft";
    }
    if (_hasCrewDraft) {
      return _editingCrewIndex != null
          ? "Update or cancel the crew member being edited"
          : "Add or clear the current crew draft";
    }
    return null;
  }

  String? _validateAll() {
    for (var step = 0; step < _totalSteps; step++) {
      final error = _validateStep(step);
      if (error != null) {
        // Show the step with the problem.
        if (step != _currentPage) _goTo(step);
        return error;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  void _goTo(int page) {
    setState(() => _currentPage = page);
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
    );
  }

  void _next() {
    final error = _validateStep(_currentPage);
    if (error != null) {
      _snack(error);
      return;
    }
    if (_currentPage < _lastPageIndex) {
      _goTo(_currentPage + 1);
    } else if (!_isEdit) {
      _submit();
    }
    // Edit: navigation never saves; only Save Changes calls the Update API.
  }

  Future<void> _close() async {
    if (_isSubmitting) return;
    if (!_hasUnsavedInput) {
      Navigator.of(context).pop();
      return;
    }
    final theme = Theme.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.cardColor,
        title: Text(_isEdit ? "Discard changes?" : "Discard Mini Series?",
            style: TextStyle(color: theme.canvasColor)),
        content: Text(
            _isEdit
                ? "Your unsaved changes to this Mini Series will be lost."
                : "The details you entered will be lost.",
            style: TextStyle(color: theme.canvasColor)),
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
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------------------
  // Uploads (same endpoint and request as before)
  // ---------------------------------------------------------------------------

  String? _uploadedUrlFromBody(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    final data = decoded['data'];
    if (data is String) return data;
    if (data is Map<String, dynamic>) {
      return ContentImageUploadResponse.fromJson(decoded).data?.fileUrl ??
          data['fileUrl']?.toString();
    }
    return null;
  }

  Future<String?> _uploadImageBytes(Uint8List bytes, String filename) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConstant.uploadContentImg),
      )..files
          .add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
      final response = await request.send();
      final body = await response.stream.bytesToString();
      return _uploadedUrlFromBody(body);
    } catch (e) {
      debugPrint("Image upload failed: $e");
      return null;
    }
  }

  /// Picks an image (web or mobile) and returns its bytes and name.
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

  Future<void> _pickPoster() async {
    if (_isSubmitting || _isPosterUploading) return;
    try {
      final picked = await _pickImageFile();
      if (picked == null || !mounted) return;
      final validation = await ImageValidationService.validateBytes(
        bytes: picked.bytes,
        fileName: picked.name,
        sizeInBytes: picked.bytes.lengthInBytes,
        type: ImageValidationType.poster,
      );
      if (!validation.isValid) {
        _snack(validation.message ?? "Invalid image");
        return;
      }
      setState(() => _isPosterUploading = true);
      final url = await _uploadImageBytes(picked.bytes, picked.name);
      if (!mounted) return;
      setState(() {
        _isPosterUploading = false;
        // Only show the new poster once it is actually uploaded, so the
        // preview never differs from the poster that will be saved.
        if (url != null) {
          _posterUrl = url;
          _posterPreview = picked.bytes;
        }
      });
      if (url == null) _snack("Poster upload failed. Please try again.");
    } catch (_) {
      if (mounted) setState(() => _isPosterUploading = false);
      _snack("Failed to pick image");
    }
  }

  Future<void> _pickMemberImage({required bool crew}) async {
    if (_isSubmitting) return;
    try {
      final picked = await _pickImageFile();
      if (picked == null || !mounted) return;
      setState(() =>
          crew ? _isCrewImageUploading = true : _isCastImageUploading = true);
      final url = await _uploadImageBytes(picked.bytes, picked.name);
      if (!mounted) return;
      setState(() {
        if (crew) {
          _isCrewImageUploading = false;
          if (url != null) {
            _crewImageUrl = url;
            _crewPreview = picked.bytes;
          }
        } else {
          _isCastImageUploading = false;
          if (url != null) {
            _castImageUrl = url;
            _castPreview = picked.bytes;
          }
        }
      });
      if (url == null) {
        _snack("${crew ? 'Crew' : 'Cast'} image upload failed");
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isCrewImageUploading = false;
          _isCastImageUploading = false;
        });
      }
      _snack("${crew ? 'Crew' : 'Cast'} image upload failed");
    }
  }

  // ---------------------------------------------------------------------------
  // Cast & crew
  // ---------------------------------------------------------------------------

  void _clearCastDraft() {
    _castNameCtrl.clear();
    _castRoleCtrl.clear();
    _castDescriptionCtrl.clear();
    setState(() {
      _castImageUrl = null;
      _castPreview = null;
      _editingCastIndex = null;
    });
  }

  void _clearCrewDraft() {
    _crewNameCtrl.clear();
    _crewRoleCtrl.clear();
    setState(() {
      _crewImageUrl = null;
      _crewPreview = null;
      _editingCrewIndex = null;
    });
  }

  /// True when another entry (not [exceptIndex]) has the same name and role.
  static bool _isDuplicateMember(List<Map<String, String>> list, String name,
      String role, int? exceptIndex) {
    String norm(String? v) => (v ?? '').trim().toLowerCase();
    for (var i = 0; i < list.length; i++) {
      if (i == exceptIndex) continue;
      if (norm(list[i]["name"]) == norm(name) &&
          norm(list[i]["role"]) == norm(role)) {
        return true;
      }
    }
    return false;
  }

  /// Adds the draft, or saves it over the entry being edited (keeping that
  /// entry's stored ID so the save updates the record instead of copying it).
  void _addCast() {
    final name = _castNameCtrl.text.trim();
    final role = _castRoleCtrl.text.trim();
    if (name.isEmpty || role.isEmpty) {
      _snack("Cast name and role are required.");
      return;
    }
    if (_isDuplicateMember(_castList, name, role, _editingCastIndex)) {
      _snack("$name is already added as $role.");
      return;
    }
    final entry = {
      "name": name,
      "role": role,
      "description": _castDescriptionCtrl.text.trim(),
      "image": _castImageUrl ?? '',
    };
    setState(() {
      final i = _editingCastIndex;
      if (i != null && i < _castList.length) {
        _castList[i] = {..._castList[i], ...entry};
      } else {
        _castList.add(entry);
      }
    });
    _clearCastDraft();
  }

  void _addCrew() {
    final name = _crewNameCtrl.text.trim();
    final role = _crewRoleCtrl.text.trim();
    if (name.isEmpty || role.isEmpty) {
      _snack("Crew name and role are required.");
      return;
    }
    if (_isDuplicateMember(_crewList, name, role, _editingCrewIndex)) {
      _snack("$name is already added as $role.");
      return;
    }
    setState(() {
      final i = _editingCrewIndex;
      final entry = {
        "name": name,
        "role": role,
        "description": i != null && i < _crewList.length
            ? (_crewList[i]["description"] ?? "")
            : "",
        "image": _crewImageUrl ?? '',
      };
      if (i != null && i < _crewList.length) {
        _crewList[i] = {..._crewList[i], ...entry};
      } else {
        _crewList.add(entry);
      }
    });
    _clearCrewDraft();
  }

  /// Loads a listed member into the draft fields for editing.
  void _startEditingMember(int index, {required bool crew}) {
    if (_isSubmitting) return;
    final list = crew ? _crewList : _castList;
    if (index >= list.length) return;
    final m = list[index];
    final image = (m["image"] ?? '').trim();
    setState(() {
      if (crew) {
        _crewNameCtrl.text = m["name"] ?? '';
        _crewRoleCtrl.text = m["role"] ?? '';
        _crewImageUrl = image.isEmpty ? null : image;
        _crewPreview = null;
        _editingCrewIndex = index;
      } else {
        _castNameCtrl.text = m["name"] ?? '';
        _castRoleCtrl.text = m["role"] ?? '';
        _castDescriptionCtrl.text = m["description"] ?? '';
        _castImageUrl = image.isEmpty ? null : image;
        _castPreview = null;
        _editingCastIndex = index;
      }
    });
  }

  void _removeMember(int index, {required bool crew}) {
    final list = crew ? _crewList : _castList;
    setState(() {
      list.removeAt(index);
      // Keep the edited entry's index pointing at the same entry.
      int? shift(int? i) =>
          i == null ? null : (i == index ? null : (i > index ? i - 1 : i));
      if (crew) {
        final was = _editingCrewIndex;
        _editingCrewIndex = shift(was);
        if (was == index) {
          _crewNameCtrl.clear();
          _crewRoleCtrl.clear();
          _crewImageUrl = null;
          _crewPreview = null;
        }
      } else {
        final was = _editingCastIndex;
        _editingCastIndex = shift(was);
        if (was == index) {
          _castNameCtrl.clear();
          _castRoleCtrl.clear();
          _castDescriptionCtrl.clear();
          _castImageUrl = null;
          _castPreview = null;
        }
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Language-specific (audio) files, edit mode
  // ---------------------------------------------------------------------------

  Future<void> _pickLanguageFile(String language) async {
    if (_isSubmitting || _languageFileUploading.contains(language)) return;
    final provider = context.read<ShortProvider>();
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ShortProvider.shortAudioExtensions,
        withData: true,
      );
      final file = picked?.files.single;
      final bytes = file?.bytes;
      if (file == null || !mounted) return;
      if (bytes == null) {
        _snack("Unable to read the selected file.");
        return;
      }
      setState(() => _languageFileUploading.add(language));
      final result = await provider.uploadShortMediaFile(
        bytes: bytes,
        fileName: file.name,
        kind: ShortMediaKind.audio,
      );
      if (!mounted) return;
      setState(() {
        _languageFileUploading.remove(language);
        // The previous file stays unless the new one was uploaded.
        if (result.isSuccess) _languageFiles[language] = result.url!;
      });
      _snack(
          isError: !result.isSuccess,
          result.isSuccess
              ? "$language audio uploaded. Click Save Changes to apply it."
              : "${result.error} The previous file was kept.");
    } catch (_) {
      if (mounted) setState(() => _languageFileUploading.remove(language));
      _snack("Unable to upload the file. The previous file was kept.");
    }
  }

  // ---------------------------------------------------------------------------
  // Languages (same source and behaviour as before)
  // ---------------------------------------------------------------------------

  Future<void> _openLanguageDialog() async {
    final provider = context.read<ShortProvider>();
    final theme = Theme.of(context);
    await provider.fetchGroupedLanguages();
    if (!mounted) return;
    final draft = List<String>.from(_selectedLanguages);
    final languageOptions = provider.languageOptions;
    final groupedOptions = provider.groupedLanguageOptions;
    _otherLanguageCtrl.text =
        draft.where((item) => !languageOptions.contains(item)).join(', ');

    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, dialogSetState) {
          final entries = groupedOptions.isEmpty
              ? {'Languages': languageOptions}.entries
              : groupedOptions.entries;
          return AlertDialog(
            backgroundColor: theme.cardColor,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text("Select Languages",
                style: TextStyle(
                    color: theme.primaryColor, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (provider.isLanguageOptionsLoading)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child:
                          CircularProgressIndicator(color: theme.primaryColor),
                    )
                  else if (provider.languageOptionsError != null)
                    Text(provider.languageOptionsError!,
                        style: TextStyle(color: theme.colorScheme.error))
                  else
                    for (final entry in entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: Text(entry.key,
                            style: TextStyle(
                                color: theme.primaryColor,
                                fontWeight: FontWeight.w700)),
                      ),
                      for (final language in entry.value)
                        CheckboxListTile(
                          value: draft.contains(language),
                          title: Text(language,
                              style: TextStyle(color: theme.canvasColor)),
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: theme.primaryColor,
                          checkColor: Colors.white,
                          onChanged: (checked) => dialogSetState(() {
                            if (checked == true) {
                              draft.add(language);
                            } else {
                              draft.remove(language);
                            }
                          }),
                        ),
                    ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _otherLanguageCtrl,
                    style: TextStyle(color: theme.canvasColor),
                    decoration: InputDecoration(
                      labelText: "Other language",
                      hintText: "Enter language name",
                      labelStyle: TextStyle(color: theme.canvasColor),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child:
                    Text("Cancel", style: TextStyle(color: theme.canvasColor)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: theme.primaryColor),
                onPressed: () {
                  final picked = draft
                      .where((item) => languageOptions.contains(item))
                      .toList();
                  for (final language in _otherLanguageCtrl.text
                      .split(',')
                      .map((item) => item.trim())
                      .where((item) => item.isNotEmpty)) {
                    if (!picked.contains(language)) picked.add(language);
                  }
                  Navigator.pop(context, picked);
                },
                child:
                    const Text("Done", style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedLanguages
        ..clear()
        ..addAll(result);
      _languageFiles.removeWhere((language, _) => !result.contains(language));
    });
  }

  // ---------------------------------------------------------------------------
  // Submit (existing Add Short Master API + cast/crew save)
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    // Two clicks in one frame both reach here before the button rebuilds.
    if (_isSubmitting) return;
    final error = _validateAll();
    if (error != null) {
      _snack(error);
      return;
    }

    final provider = context.read<ShortProvider>();
    setState(() => _isSubmitting = true);
    try {
      final mediaHouse = await LocalSharePreferences().getMediaHouse();
      if (!mounted) return;
      if (mediaHouse == null) {
        _snack("Sorry, Production House is not available.");
        return;
      }

      var shortId = _createdShortId;
      if (shortId == null) {
        final body = AddShortMaster.buildRequestBody(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          category: _categoryValue,
          creatorName: _creatorCtrl.text,
          posterUrl: _posterUrl,
          languages: _selectedLanguages,
          languageFiles: _languageFiles,
          totalParts: int.parse(_partsCtrl.text.trim()),
          coinsPerPart: AddShortMaster.parsePrice(_coinsCtrl.text)!,
          rentalDuration: _rentalDuration ?? '',
          isTrending: _isTrending,
          crew: _crewList,
          mediaHouseId: mediaHouse.id,
          now: DateTime.now(),
        );
        final result = await provider.createShortMasterWithResult(body);
        if (!mounted) return;
        if (!result.isSuccess) {
          _snack(result.message);
          return;
        }
        _createdMessage = result.message;

        final newId = result.shortId;
        if (newId == null || newId <= 0) {
          // The series exists but cannot be referenced: close instead of
          // letting a retry create a second one.
          Navigator.of(context).pop(true);
          _pageSnack(_castList.isEmpty && _crewList.isEmpty
              ? result.message
              : "${result.message}. Cast and crew were not saved because the new Mini Series ID was not returned.");
          return;
        }
        shortId = newId;
        _createdShortId = newId;
      }

      final castCrewSaved = await provider.saveShortCastCrewMembers(
        shortId: shortId,
        members: [..._castList, ..._crewList],
      );
      if (!mounted) return;
      if (!castCrewSaved) {
        _snack(
            "Mini Series saved, but cast and crew save failed. Submit again to retry cast and crew only.");
        return;
      }

      Navigator.of(context).pop(true);
      _pageSnack(_createdMessage ?? "Mini Series created successfully");
    } catch (e) {
      debugPrint("Add Mini Series failed: $e");
      _snack(_createdShortId != null
          ? "Mini Series created, but cast and crew could not be saved. Submit again to retry them."
          : "Mini Series could not be created. Please try again.");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Edit: saves the series through the existing Update Short Master API,
  /// then its cast and crew through the existing Cast APIs. A failure keeps
  /// the form open with everything entered, so Save can simply be retried.
  Future<void> _submitEdit() async {
    debugPrint("[Edit Mini Series] Save Changes clicked");
    if (_isSubmitting) {
      debugPrint("[Edit Mini Series] ignored: a save is already running");
      return;
    }
    setState(() => _formMessage = null);
    final existing = _existing!;
    final error = _validateAll();
    debugPrint("[Edit Mini Series] validation: ${error ?? 'ok'}");
    if (error != null) {
      _report(error);
      return;
    }
    final shortId = existing.id;
    debugPrint("[Edit Mini Series] Mini Series ID: $shortId");
    if (shortId == null) {
      _report("This Mini Series has no ID and cannot be updated.");
      return;
    }
    final provider = context.read<ShortProvider>();
    setState(() => _isSubmitting = true);
    try {
      final mediaHouse = await LocalSharePreferences().getMediaHouse();
      if (!mounted) return;
      debugPrint("[Edit Mini Series] mediaHouseId: "
          "${existing.mediaHouseId ?? mediaHouse?.id}");
      if (existing.mediaHouseId == null && mediaHouse?.id == null) {
        _report("Production house not found. Please sign in again.");
        return;
      }
      final body = AddShortMaster.buildUpdateRequestBody(
        existing: existing,
        title: _titleCtrl.text,
        description: _descCtrl.text,
        category: _categoryValue,
        creatorName: _creatorCtrl.text,
        posterUrl: _posterUrl,
        languages: _selectedLanguages,
        languageFiles: _languageFiles,
        totalParts: int.parse(_partsCtrl.text.trim()),
        coinsPerPart: AddShortMaster.parsePrice(_coinsCtrl.text)!,
        rentalDuration: _rentalDuration ?? '',
        isTrending: _isTrending,
        crew: _crewList,
        mediaHouseId: mediaHouse?.id,
      );
      final result =
          await provider.updateShortMasterWithResult(body, '$shortId');
      if (!mounted) return;
      if (!result.isSuccess) {
        _report(result.message);
        return;
      }

      final castResult = await provider.syncShortCastCrew(
        shortId: shortId,
        loaded: _loadedCast,
        loadedForShort: _castLoaded,
        casts: _castList,
        crews: _crewList,
      );
      if (!mounted) return;
      if (!castResult.isSuccess) {
        await _reloadCastIds(shortId);
        if (!mounted) return;
        _report("${result.message}. Cast and crew were not fully saved: "
            "${castResult.message} Click Save Changes to retry.");
        return;
      }
      debugPrint("[Edit Mini Series] saved: ${result.message}");
      Navigator.of(context).pop(true);
      _pageSnack(result.message); // shown on the refreshed details page
    } catch (e, s) {
      // Never fail silently before or after the request.
      debugPrint("[Edit Mini Series] save failed: $e\n$s");
      _report("The changes could not be saved: $e");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// After a partly applied cast save, re-reads the stored records and links
  /// form entries to records created meanwhile, so a retry neither inserts
  /// them again nor loses the user's unsaved edits.
  Future<void> _reloadCastIds(int shortId) async {
    final records =
        await context.read<ShortProvider>().loadShortCastRecords(shortId);
    if (records == null || !mounted) return;
    final crewNames = _crewList.map((m) => m["name"] ?? '').toList();
    final form =
        ShortProvider.mapShortCastRecords(records, crewNames: crewNames);
    setState(() {
      _loadedCast = form.loaded;
      _castLoaded = true;
      ShortProvider.attachStoredCastIds(_castList, _loadedCast, crew: false);
      ShortProvider.attachStoredCastIds(_crewList, _loadedCast, crew: true);
    });
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height - 80,
        ),
        // Same frame as Upload Movie / Series (inset, rounded, shadow).
        margin: EdgeInsets.all(_isMobile ? 8 : 20),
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
            _buildHeader(theme),
            _buildProgressIndicator(theme),
            Flexible(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _page(_languageStep(theme)),
                  _page(_languageFilesStep(theme)),
                  _page(_basicInfoStep(theme)),
                  _page(_configStep(theme)),
                  _page(_castCrewStep(theme)),
                  _page(_reviewStep(theme)),
                ],
              ),
            ),
            if (_formMessage != null) _formMessageBanner(theme),
            _buildFooter(theme),
          ],
        ),
      ),
    );
  }

  Widget _formMessageBanner(ThemeData theme) {
    return Container(
      key: const Key('miniSeriesFormMessage'),
      width: double.infinity,
      margin:
          EdgeInsets.fromLTRB(_isMobile ? 14 : 24, 0, _isMobile ? 14 : 24, 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: (_formMessageIsError ? Colors.red : Colors.green)
            .withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: (_formMessageIsError ? Colors.red : Colors.green)
                .withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
              _formMessageIsError
                  ? Icons.error_outline
                  : Icons.check_circle_outline,
              color: _formMessageIsError ? Colors.red : Colors.green,
              size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _formMessage!,
              style: TextStyle(color: theme.canvasColor, fontSize: 13),
            ),
          ),
          IconButton(
            tooltip: "Dismiss",
            onPressed: () => setState(() => _formMessage = null),
            icon: Icon(Icons.close, size: 18, color: theme.canvasColor),
          ),
        ],
      ),
    );
  }

  Widget _page(List<Widget> children) => SingleChildScrollView(
        padding: EdgeInsets.all(_isMobile ? 14 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );

  Widget _buildHeader(ThemeData theme) {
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
                _isEdit ? "Edit Mini Series" : "Upload Mini Series",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.primaryColor,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _stepTitles[_currentPage],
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
          right: 5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.primaryColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              "Step ${_currentPage + 1}/$_totalSteps",
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ),
        Positioned(
          top: 5,
          left: 5,
          child: IconButton(
            tooltip: "Close",
            onPressed: _isSubmitting ? null : _close,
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

  Widget _buildProgressIndicator(ThemeData theme) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: _isMobile ? 14 : 24, vertical: _isMobile ? 12 : 16),
      child: Row(
        children: List.generate(_totalSteps, (index) {
          final isActive = index <= _currentPage;
          return Expanded(
            child: GestureDetector(
              // Edit: any section can be opened directly.
              onTap: _isEdit && !_isSubmitting ? () => _goTo(index) : null,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: isActive
                              ? theme.primaryColor
                              : theme.dividerColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    if (index < _lastPageIndex) const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildFooter(ThemeData theme) {
    final isLast = _currentPage == _lastPageIndex;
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
              key: const Key('miniSeriesBack'),
              onPressed: _isSubmitting
                  ? null
                  : (_currentPage > 0 ? () => _goTo(_currentPage - 1) : _close),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                side: BorderSide(color: theme.primaryColor),
                foregroundColor: theme.primaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(_currentPage > 0 ? "Previous" : "Cancel"),
            ),
          ),
          const SizedBox(width: 12),
          if (_isEdit && !isLast) ...[
            Expanded(
              child: OutlinedButton(
                key: const Key('miniSeriesStepNext'),
                onPressed: _isSubmitting ? null : () => _goTo(_currentPage + 1),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: BorderSide(color: theme.primaryColor),
                  foregroundColor: theme.primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text("Next"),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: ElevatedButton(
              key: Key(_isEdit ? 'miniSeriesSave' : 'miniSeriesNext'),
              // Edit: this is Save Changes, the only control that calls the
              // Update API (Previous / Next only change the step).
              onPressed: _isSubmitting
                  ? null
                  : _isEdit
                      ? _submitEdit
                      : _next,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      _isEdit ? "Save Changes" : (isLast ? "Submit" : "Next")),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------- Step 1 --------------------------------------

  List<Widget> _basicInfoStep(ThemeData theme) => [
        UploadFormHelpers.buildSectionCard(
          "Basic Information",
          [
            CustomTextField(
              controller: _titleCtrl,
              hintText: "Enter mini series title",
              label: "Mini Series Title",
              textInputType: TextInputType.text,
              showRequiredAsterisk: true,
              isValidator: false,
            ),
            CustomTextField(
              controller: _descCtrl,
              hintText: "Enter a short description (at least 10 characters)",
              label: "Description",
              maxLine: 4,
              textInputType: TextInputType.multiline,
              showRequiredAsterisk: true,
              isValidator: false,
            ),
            _twoColumns([
              _dropdown(
                theme,
                label: "Category",
                value: _category,
                items: [...genres, _otherCategory],
                onChanged: (v) => setState(() => _category = v),
              ),
              CustomTextField(
                controller: _creatorCtrl,
                hintText: "Enter creator name",
                label: "Creator Name",
                textInputType: TextInputType.text,
                showRequiredAsterisk: true,
                isValidator: false,
              ),
            ]),
            if (_category == _otherCategory)
              CustomTextField(
                controller: _customCategoryCtrl,
                hintText: "Enter category (e.g. Inspirational)",
                label: "Custom Category",
                textInputType: TextInputType.text,
                showRequiredAsterisk: true,
                isValidator: false,
              ),
          ],
          theme,
        ),
        const SizedBox(height: 16),
        _posterSection(theme),
      ];

  // ---------------------------- Step 2 --------------------------------------

  // ---------------------------- Step 1: languages ---------------------------

  List<Widget> _languageStep(ThemeData theme) => [
        UploadFormHelpers.buildSectionCard(
          "Languages",
          [
            Text(
              "Choose the languages this Mini Series is available in. "
              "You can add each language's audio file in the next step.",
              style: TextStyle(
                fontSize: 13,
                color: theme.canvasColor.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 14),
            _fieldLabel(theme, "Languages",
                required: !_isEdit ||
                    (_existing!.languageList?.isNotEmpty ?? false)),
            const SizedBox(height: 8),
            _selectorField(
              theme,
              key: const Key('miniSeriesLanguages'),
              text: _selectedLanguages.isEmpty
                  ? "Select Languages"
                  : _selectedLanguages.join(", "),
              placeholder: _selectedLanguages.isEmpty,
              onTap: _isSubmitting ? null : _openLanguageDialog,
            ),
            if (_selectedLanguages.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final language in _selectedLanguages)
                    Chip(
                      label: Text(language),
                      onDeleted: _isSubmitting
                          ? null
                          : () => setState(() {
                                _selectedLanguages.remove(language);
                                _languageFiles.remove(language);
                              }),
                    ),
                ],
              ),
            ],
          ],
          theme,
        ),
      ];

  // ---------------------------- Step 2: language files -----------------------

  List<Widget> _languageFilesStep(ThemeData theme) => [
        UploadFormHelpers.buildSectionCard(
          "Language-wise Audio Files",
          [
            Text(
              "Optional: upload an audio track for each selected language "
              "(MP3, WAV, AAC or M4A).",
              style: TextStyle(
                fontSize: 13,
                color: theme.canvasColor.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 14),
            if (_selectedLanguages.isEmpty)
              Text(
                "No languages selected yet. Go back to step 1 to choose them.",
                style: TextStyle(
                  fontSize: 13,
                  color: theme.canvasColor.withValues(alpha: 0.7),
                ),
              )
            else
              for (final language in _selectedLanguages)
                _languageFileRow(theme, language),
          ],
          theme,
        ),
      ];

  Widget _posterSection(ThemeData theme) => UploadFormHelpers.buildSectionCard(
        "Poster",
        [
          _fieldLabel(theme, "Poster",
              required: !_isEdit || (_existing!.poster ?? '').trim().isNotEmpty),
          const SizedBox(height: 8),
          _posterTile(theme),
          const SizedBox(height: 6),
          Text(
            ImageValidationService.guidelineFor(ImageValidationType.poster),
            style: TextStyle(
              fontSize: 12,
              color: theme.canvasColor.withValues(alpha: 0.65),
            ),
          ),
        ],
        theme,
      );

  Widget _languageFileRow(ThemeData theme, String language) {
    final url = _languageFiles[language];
    final uploading = _languageFileUploading.contains(language);
    return Container(
      key: Key('miniSeriesLanguageFile:$language'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Icon(url == null ? Icons.audiotrack_outlined : Icons.audiotrack,
              color: url == null ? theme.primaryColor : Colors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(language,
                    style: TextStyle(
                        color: theme.canvasColor, fontWeight: FontWeight.w600)),
                Text(
                  uploading
                      ? "Uploading..."
                      : url == null
                          ? "No audio file"
                          : Uri.tryParse(url)?.pathSegments.lastOrNull ?? url,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.canvasColor.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
          if (uploading)
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: theme.primaryColor),
            )
          else ...[
            TextButton(
              onPressed:
                  _isSubmitting ? null : () => _pickLanguageFile(language),
              child: Text(url == null ? "Upload" : "Replace"),
            ),
            if (url != null)
              IconButton(
                tooltip: "Remove file",
                onPressed: _isSubmitting
                    ? null
                    : () => setState(() => _languageFiles.remove(language)),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
              ),
          ],
        ],
      ),
    );
  }

  Widget _posterTile(ThemeData theme) {
    final networkPoster = _posterPreview == null ? _posterUrl : null;
    final uploaded = _posterPreview != null || networkPoster != null;
    return InkWell(
      key: const Key('miniSeriesPoster'),
      onTap: _isSubmitting || _isPosterUploading ? null : _pickPoster,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: uploaded ? 200 : 120,
        width: double.infinity,
        decoration: BoxDecoration(
          color: uploaded
              ? Colors.green.withValues(alpha: 0.08)
              : theme.primaryColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: uploaded
                ? Colors.green.withValues(alpha: 0.4)
                : theme.primaryColor.withValues(alpha: 0.3),
          ),
        ),
        child: _isPosterUploading
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: theme.primaryColor),
                    const SizedBox(height: 10),
                    Text("Uploading poster...",
                        style: TextStyle(color: theme.primaryColor)),
                  ],
                ),
              )
            : uploaded
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: _posterPreview != null
                            ? Image.memory(_posterPreview!, fit: BoxFit.contain)
                            : Image.network(
                                networkPoster!,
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
                        child: ElevatedButton.icon(
                          onPressed: _isSubmitting ? null : _pickPoster,
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text("Replace"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.primaryColor,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  )
                : Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_upload_outlined,
                            color: theme.primaryColor),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            "Upload Poster",
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: theme.primaryColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  // ---------------------------- Step 3 --------------------------------------

  List<Widget> _configStep(ThemeData theme) => [
        UploadFormHelpers.buildSectionCard(
          "Mini Series Configuration",
          [
            _twoColumns([
              CustomTextField(
                controller: _partsCtrl,
                hintText: "e.g. 7",
                label: "Total Episodes / Parts",
                textInputType: TextInputType.number,
                showRequiredAsterisk: true,
                isValidator: false,
              ),
              CustomTextField(
                controller: _coinsCtrl,
                hintText: "e.g. 1 or 1.5",
                label: "Coins Per Episode",
                textInputType:
                    const TextInputType.numberWithOptions(decimal: true),
                showRequiredAsterisk: true,
                isValidator: false,
              ),
            ]),
            _dropdown(
              theme,
              label: "Rental Duration",
              value: _rentalDuration,
              items: _rentalItems,
              onChanged: (v) => setState(() => _rentalDuration = v),
            ),
          ],
          theme,
        ),
        const SizedBox(height: 16),
        UploadFormHelpers.buildSectionCard(
          "Content Settings",
          [
            UploadFormHelpers.buildModernToggleRow(
              "Trending",
              "Mark this Mini Series as trending",
              _isTrending,
              (value) {
                if (!_isSubmitting) setState(() => _isTrending = value);
              },
              theme,
            ),
          ],
          theme,
        ),
      ];

  // ---------------------------- Step 4 --------------------------------------

  List<Widget> _castCrewStep(ThemeData theme) => [
        if (_isEdit && (_isCastLoading || _castLoadError != null))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                if (_isCastLoading)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: theme.primaryColor),
                  )
                else
                  const Icon(Icons.warning_amber_rounded,
                      color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isCastLoading
                        ? "Loading cast and crew..."
                        : _castLoadError!,
                    style: TextStyle(color: theme.canvasColor, fontSize: 13),
                  ),
                ),
                if (!_isCastLoading)
                  TextButton(onPressed: _loadCast, child: const Text("Retry")),
              ],
            ),
          ),
        UploadFormHelpers.buildSectionCard(
          "Cast",
          [
            _twoColumns([
              CustomTextField(
                controller: _castNameCtrl,
                hintText: "Enter cast name",
                label: "Cast Name",
                textInputType: TextInputType.text,
                isValidator: false,
              ),
              CustomTextField(
                controller: _castRoleCtrl,
                hintText: "Enter cast role",
                label: "Cast Role",
                textInputType: TextInputType.text,
                isValidator: false,
              ),
            ]),
            CustomTextField(
              controller: _castDescriptionCtrl,
              hintText: "Enter cast description",
              label: "Cast Description",
              maxLine: 2,
              textInputType: TextInputType.text,
              isValidator: false,
            ),
            _memberImageTile(theme,
                label: "Cast Image",
                preview: _castPreview,
                imageUrl: _castImageUrl,
                uploading: _isCastImageUploading,
                onTap: () => _pickMemberImage(crew: false)),
            const SizedBox(height: 12),
            _draftButtons(theme,
                addLabel:
                    _editingCastIndex != null ? "Update Cast" : "Add Cast",
                clearLabel:
                    _editingCastIndex != null ? "Cancel Edit" : "Clear Draft",
                onAdd: _addCast,
                onClear: _clearCastDraft),
            _memberList(theme, "Added Casts", _castList, crew: false),
          ],
          theme,
        ),
        const SizedBox(height: 16),
        UploadFormHelpers.buildSectionCard(
          "Crew",
          [
            _twoColumns([
              CustomTextField(
                controller: _crewNameCtrl,
                hintText: "Enter crew name",
                label: "Crew Name",
                textInputType: TextInputType.text,
                isValidator: false,
              ),
              CustomTextField(
                controller: _crewRoleCtrl,
                hintText: "Enter crew role (Director/Writer/Producer)",
                label: "Crew Role",
                textInputType: TextInputType.text,
                isValidator: false,
              ),
            ]),
            _memberImageTile(theme,
                label: "Crew Image",
                preview: _crewPreview,
                imageUrl: _crewImageUrl,
                uploading: _isCrewImageUploading,
                onTap: () => _pickMemberImage(crew: true)),
            const SizedBox(height: 12),
            _draftButtons(theme,
                addLabel:
                    _editingCrewIndex != null ? "Update Crew" : "Add Crew",
                clearLabel:
                    _editingCrewIndex != null ? "Cancel Edit" : "Clear Draft",
                onAdd: _addCrew,
                onClear: _clearCrewDraft),
            _memberList(theme, "Added Crews", _crewList, crew: true),
          ],
          theme,
        ),
      ];

  // ---------------------------- Step 6: review --------------------------------

  List<Widget> _reviewStep(ThemeData theme) {
    String orDash(String v) => v.trim().isEmpty ? '-' : v.trim();
    String names(List<Map<String, String>> members) => members.isEmpty
        ? 'None'
        : members
            .map((m) => (m['role'] ?? '').trim().isEmpty
                ? (m['name'] ?? '')
                : "${m['name']} (${m['role']})")
            .join(', ');
    final price = AddShortMaster.parsePrice(_coinsCtrl.text);
    return [
      _reviewCard(theme, "Languages", _stepLanguages, [
        _infoRow(theme, "Languages",
            _selectedLanguages.isEmpty ? '-' : _selectedLanguages.join(', ')),
        for (final language in _selectedLanguages)
          _infoRow(
              theme,
              "$language audio",
              _languageFiles[language] == null
                  ? 'No file'
                  : (Uri.tryParse(_languageFiles[language]!)
                          ?.pathSegments
                          .lastOrNull ??
                      'Uploaded')),
      ]),
      _reviewCard(theme, "Basic Information", _stepBasic, [
        _infoRow(theme, "Title", orDash(_titleCtrl.text)),
        _infoRow(theme, "Category", orDash(_categoryValue)),
        _infoRow(theme, "Creator", orDash(_creatorCtrl.text)),
        _infoRow(theme, "Description", orDash(_descCtrl.text)),
        _infoRow(theme, "Poster", _posterUrl == null ? 'Not uploaded' : 'Uploaded'),
      ]),
      _reviewCard(theme, "Configuration", _stepConfig, [
        _infoRow(theme, "Total Episodes", orDash(_partsCtrl.text)),
        _infoRow(theme, "Coins Per Episode", price == null ? '-' : '$price'),
        _infoRow(theme, "Rental Duration", orDash(_rentalDuration ?? '')),
        _infoRow(theme, "Trending", _isTrending ? 'Yes' : 'No'),
      ]),
      _reviewCard(theme, "Cast & Crew", _stepCastCrew, [
        _infoRow(theme, "Cast", names(_castList)),
        _infoRow(theme, "Crew", names(_crewList)),
      ]),
      if (_isEdit)
        UploadFormHelpers.buildSectionCard(
          "Other Information",
          [
            Text(
              "Managed by the system and kept unchanged when you save.",
              style: TextStyle(
                fontSize: 12,
                color: theme.canvasColor.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 8),
            _infoRow(theme, "Views", '${_existing!.viewCount ?? 0}'),
            _infoRow(theme, "Likes", '${_existing!.likeCount ?? 0}'),
            _infoRow(
                theme, "Episodes Added", '${_existing!.parts?.length ?? 0}'),
            if (_existing!.approvalStatus != null)
              _infoRow(theme, "Approval Status", _existing!.approvalStatus!),
            if (_existing!.uploadDateTime != null)
              _infoRow(theme, "Uploaded", _existing!.uploadDateTime!),
            if (_existing!.approvedDateTime != null)
              _infoRow(theme, "Approved", _existing!.approvedDateTime!),
          ],
          theme,
        ),
    ];
  }

  Widget _reviewCard(
      ThemeData theme, String title, int step, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: UploadFormHelpers.buildSectionCard(
        title,
        [
          ...rows,
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: Key('miniSeriesReviewEdit:$step'),
              onPressed: _isSubmitting ? null : () => _goTo(step),
              icon: Icon(Icons.edit_outlined,
                  size: 16, color: theme.primaryColor),
              label: Text("Edit",
                  style: TextStyle(color: theme.primaryColor)),
            ),
          ),
        ],
        theme,
      ),
    );
  }

  Widget _infoRow(ThemeData theme, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 140,
              child: Text(label,
                  style: TextStyle(
                      color: theme.canvasColor.withValues(alpha: 0.65),
                      fontSize: 13)),
            ),
            Expanded(
              child: Text(value,
                  style: TextStyle(
                      color: theme.canvasColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ),
          ],
        ),
      );

  // ---------------------------- Shared pieces --------------------------------

  Widget _twoColumns(List<Widget> children) {
    if (_isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      );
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

  /// Same label style as [CustomTextField] so all fields line up.
  Widget _fieldLabel(ThemeData theme, String label, {bool required = false}) {
    return RichText(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
        children: [
          if (required)
            const TextSpan(text: ' *', style: TextStyle(color: Colors.red)),
        ],
      ),
    );
  }

  /// Same look as [UploadFormHelpers.buildModernDropdownField], but bound to
  /// this form's state (that helper is wired to the movie form provider).
  Widget _dropdown(
    ThemeData theme, {
    required String label,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(theme, label, required: true),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.dividerColor),
            ),
            child: DropdownButtonFormField<String>(
              key: Key('miniSeriesDropdown:$label'),
              initialValue: items.contains(value) ? value : null,
              isExpanded: true,
              hint: Text(
                "Select $label",
                style: TextStyle(
                  color: theme.canvasColor.withValues(alpha: 0.6),
                  fontSize: 14,
                ),
              ),
              items: [
                for (final item in items)
                  DropdownMenuItem(
                    value: item,
                    child: Text(item,
                        style:
                            TextStyle(fontSize: 14, color: theme.canvasColor)),
                  ),
              ],
              onChanged: _isSubmitting ? null : onChanged,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: theme.cardColor,
              ),
              dropdownColor: theme.cardColor,
              icon: Icon(Icons.keyboard_arrow_down, color: theme.primaryColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectorField(
    ThemeData theme, {
    Key? key,
    required String text,
    required bool placeholder,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: theme.dividerColor),
          borderRadius: BorderRadius.circular(12),
          color: theme.cardColor,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  color: placeholder
                      ? theme.canvasColor.withValues(alpha: 0.6)
                      : theme.canvasColor,
                ),
              ),
            ),
            Icon(Icons.keyboard_arrow_down, color: theme.primaryColor),
          ],
        ),
      ),
    );
  }

  Widget _memberImageTile(
    ThemeData theme, {
    required String label,
    required Uint8List? preview,
    String? imageUrl,
    required bool uploading,
    required VoidCallback onTap,
  }) {
    final hasImage = preview != null || (imageUrl ?? '').isNotEmpty;
    return InkWell(
      onTap: _isSubmitting || uploading ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 80,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: hasImage
              ? Colors.green.withValues(alpha: 0.08)
              : theme.primaryColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hasImage
                ? Colors.green.withValues(alpha: 0.4)
                : theme.primaryColor.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (uploading)
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: theme.primaryColor),
              )
            else if (preview != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.memory(preview,
                    width: 48, height: 48, fit: BoxFit.cover),
              )
            else if (hasImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.network(imageUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _avatar(theme)),
              )
            else
              Icon(Icons.cloud_upload_outlined, color: theme.primaryColor),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                uploading
                    ? "Uploading $label..."
                    : hasImage
                        ? "$label Uploaded (tap to replace)"
                        : "Upload $label",
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: hasImage ? Colors.green : theme.primaryColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _draftButtons(
    ThemeData theme, {
    required String addLabel,
    String clearLabel = "Clear Draft",
    required VoidCallback onAdd,
    required VoidCallback onClear,
  }) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _isSubmitting ? null : onAdd,
            icon: const Icon(Icons.add),
            label: Text(addLabel),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.primaryColor,
              side:
                  BorderSide(color: theme.primaryColor.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _isSubmitting ? null : onClear,
            icon: const Icon(Icons.clear),
            label: Text(clearLabel),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: BorderSide(color: Colors.red.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _memberList(
      ThemeData theme, String title, List<Map<String, String>> members,
      {required bool crew}) {
    final editingIndex = crew ? _editingCrewIndex : _editingCastIndex;
    if (members.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          "$title (${members.length})",
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: theme.canvasColor,
          ),
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < members.length; index++)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: theme.cardColor.withValues(alpha: 0.5),
              border: Border.all(
                  color: index == editingIndex
                      ? theme.primaryColor
                      : theme.dividerColor),
            ),
            child: Row(
              children: [
                if ((members[index]["image"] ?? '').isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.network(
                      members[index]["image"]!,
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _avatar(theme),
                    ),
                  )
                else
                  _avatar(theme),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        members[index]["name"] ?? "",
                        style: TextStyle(
                          color: theme.canvasColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if ((members[index]["role"] ?? '').isNotEmpty)
                        Text(
                          members[index]["role"]!,
                          style: TextStyle(
                            color: theme.canvasColor.withValues(alpha: 0.65),
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('miniSeriesEdit${crew ? 'Crew' : 'Cast'}:$index'),
                  tooltip: "Edit",
                  onPressed: _isSubmitting
                      ? null
                      : () => _startEditingMember(index, crew: crew),
                  icon: Icon(Icons.edit_outlined, color: theme.primaryColor),
                ),
                IconButton(
                  tooltip: "Remove",
                  onPressed: _isSubmitting
                      ? null
                      : () => _removeMember(index, crew: crew),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _avatar(ThemeData theme) => CircleAvatar(
        radius: 20,
        backgroundColor: theme.primaryColor.withValues(alpha: 0.15),
        child: Icon(Icons.person, color: theme.primaryColor, size: 22),
      );
}
