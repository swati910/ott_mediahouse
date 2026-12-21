import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:universal_html/html.dart' as html;
import '../../data/models/response/image_upload_response.dart';

import '../core/constant/api_constant.dart';
import '../core/network/api_helper.dart';

/// Type of file uploaded into a registration document field.
enum SignUpUploadKind { image, pdf }

class _PendingSignUpUpload {
  final Uint8List bytes;
  final String fileName;
  final SignUpUploadKind kind;
  const _PendingSignUpUpload({
    required this.bytes,
    required this.fileName,
    required this.kind,
  });

  String get mimeType {
    if (kind == SignUpUploadKind.pdf) return 'application/pdf';
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}

class SignUpProvider extends ChangeNotifier {
  static const Set<String> _excludedSignupKeys = {
    'postCount',
    'totalViews',
    'totalReveneu',
    'confirmPassword',
  };

  final Map<String, TextEditingController> _controllers = {
    'accountHolderName': TextEditingController(),
    'address': TextEditingController(),
    'addressProof': TextEditingController(),
    'adharCard': TextEditingController(),
    'area': TextEditingController(),
    'bankAccountNumber': TextEditingController(),
    'bankIFSCNumber': TextEditingController(),
    'bankName': TextEditingController(),
    'bankProof': TextEditingController(),
    'ceoEmail': TextEditingController(),
    'ceoMobile': TextEditingController(),
    'ceoName': TextEditingController(),
    'city': TextEditingController(),
    'contactNumber': TextEditingController(),
    'country': TextEditingController(),
    'directorEmail': TextEditingController(),
    'directorMobile': TextEditingController(),
    'directorName': TextEditingController(),
    'designation': TextEditingController(),
    'discription': TextEditingController(),
    'district': TextEditingController(),
    'dob': TextEditingController(),
    'email': TextEditingController(),
    'emailId': TextEditingController(),
    'firmType': TextEditingController(),
    'gstCertificates': TextEditingController(),
    'identityProof': TextEditingController(),
    'logo': TextEditingController(),
    'mediaHouseName': TextEditingController(),
    'mobileNumber': TextEditingController(),
    'officeBuilding': TextEditingController(),
    'panCard': TextEditingController(),
    'password': TextEditingController(),
    'confirmPassword': TextEditingController(),
    'pincode': TextEditingController(),
    'postCount': TextEditingController(),
    'profileImage': TextEditingController(),
    'refferedBy': TextEditingController(),
    'registrationCertificate': TextEditingController(),
    'shopAct': TextEditingController(),
    'state': TextEditingController(),
    'taluka': TextEditingController(),
    'totalReveneu': TextEditingController(),
    'totalViews': TextEditingController(),
  };

  bool _isSubmitting = false;
  bool get isSubmitting => _isSubmitting;
  final Map<String, bool> _uploadingByKey = {};
  final List<String> _countryOptions = [];
  List<String> get countryOptions => _countryOptions;
  final List<String> _stateOptions = [];
  List<String> get stateOptions => _stateOptions;
  bool _isLoadingCountries = false;
  bool get isLoadingCountries => _isLoadingCountries;
  bool _isLoadingStates = false;
  bool get isLoadingStates => _isLoadingStates;

  bool isUploadingField(String key) => _uploadingByKey[key] ?? false;

  TextEditingController controller(String key) {
    return _controllers[key]!;
  }

  List<String> get allKeys => _controllers.keys.toList(growable: false);

  Map<String, String> _buildPayload() {
    final Map<String, String> payload = {};
    for (final entry in _controllers.entries) {
      if (_excludedSignupKeys.contains(entry.key)) {
        continue;
      }
      payload[entry.key] = entry.value.text.trim();
    }
    payload['postCount'] = '0';
    payload['totalReveneu'] = '0';
    payload['totalViews'] = '0';
    return payload;
  }

  Future<void> fetchCountriesIfNeeded() async {
    if (_countryOptions.isNotEmpty || _isLoadingCountries) return;
    await fetchCountries();
  }

  Future<void> fetchCountries() async {
    _isLoadingCountries = true;
    notifyListeners();
    try {
      final response = await http.get(
        Uri.parse('https://countriesnow.space/api/v0.1/countries/positions'),
      );
      if (response.statusCode != 200) return;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = (body['data'] as List<dynamic>? ?? const []);
      _countryOptions
        ..clear()
        ..addAll(
          data
              .map((e) => (e as Map<String, dynamic>)['name']?.toString() ?? '')
              .where((e) => e.trim().isNotEmpty),
        );
      _countryOptions
          .sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } catch (_) {
      // silent fallback
    } finally {
      _isLoadingCountries = false;
      notifyListeners();
    }
  }

  Future<void> fetchStatesByCountry(String country) async {
    _isLoadingStates = true;
    notifyListeners();
    try {
      final response = await http.post(
        Uri.parse('https://countriesnow.space/api/v0.1/countries/states'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'country': country}),
      );
      if (response.statusCode != 200) return;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>?;
      final states = (data?['states'] as List<dynamic>? ?? const []);
      _stateOptions
        ..clear()
        ..addAll(
          states
              .map((e) => (e as Map<String, dynamic>)['name']?.toString() ?? '')
              .where((e) => e.trim().isNotEmpty),
        );
      _stateOptions.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    } catch (_) {
      _stateOptions.clear();
    } finally {
      _isLoadingStates = false;
      notifyListeners();
    }
  }

  Future<void> selectCountryAndLoadStates(String country) async {
    _controllers['country']?.text = country.trim();
    _controllers['state']?.clear();
    _stateOptions.clear();
    notifyListeners();
    if (country.trim().isEmpty) return;
    await fetchStatesByCountry(country.trim());
  }

  Future<Map<String, dynamic>> submitSignUp() async {
    _isSubmitting = true;
    notifyListeners();

    try {
      final apiHelper = ApiHelper();
      final payload = _buildPayload();
      final response =
          await apiHelper.postApiWithBody(ApiConstant.saveMediaHouse, payload);
      debugPrint(ApiConstant.saveMediaHouse);
      debugPrint(payload.toString());
      debugPrint(response.body);

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final bool apiSuccess = (decoded['success'] == true) ||
          (decoded['isSuccess'] == true) ||
          (response.statusCode == 200 || response.statusCode == 201);

      return {
        'success': apiSuccess,
        'message': decoded['message'] ??
            (apiSuccess
                ? 'Production house registered successfully'
                : 'Signup failed'),
        'data': decoded,
      };
    } catch (error) {
      return {
        'success': false,
        'message': 'Unable to sign up. Please try again.',
      };
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Document uploads (photo or PDF per document field)
  // ---------------------------------------------------------------------------
  static const List<String> imageExtensions = ['jpg', 'jpeg', 'png', 'webp'];
  static const List<String> pdfExtensions = ['pdf'];
  static const int maxImageBytes = 5 * 1024 * 1024;
  static const int maxPdfBytes = 10 * 1024 * 1024;

  final Map<String, double> _progressByKey = {};
  final Map<String, int> _sentBytesByKey = {};
  final Map<String, int> _totalBytesByKey = {};
  final Map<String, String> _errorByKey = {};
  final Map<String, String> _fileNameByKey = {};
  final Map<String, SignUpUploadKind> _kindByKey = {};
  final Map<String, _PendingSignUpUpload> _retryByKey = {};

  /// Upload progress for [key], 0..1, from actual bytes sent.
  double uploadProgress(String key) => _progressByKey[key] ?? 0;
  int uploadedBytes(String key) => _sentBytesByKey[key] ?? 0;
  int totalBytes(String key) => _totalBytesByKey[key] ?? 0;

  /// Last upload error for [key], shown with a Retry action.
  String? uploadError(String key) => _errorByKey[key];
  bool canRetryUpload(String key) => _retryByKey.containsKey(key);

  /// File name of the uploaded document, or the name derived from its URL.
  String uploadedFileName(String key) {
    final name = _fileNameByKey[key];
    if (name != null && name.isNotEmpty) return name;
    final url = _controllers[key]?.text.trim() ?? '';
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    return segments.isEmpty ? url : Uri.decodeComponent(segments.last);
  }

  /// Whether the document stored for [key] is a PDF.
  bool isPdfUpload(String key) {
    final kind = _kindByKey[key];
    if (kind != null) return kind == SignUpUploadKind.pdf;
    final url = (_controllers[key]?.text ?? '').toLowerCase();
    return (Uri.tryParse(url)?.path ?? url).endsWith('.pdf');
  }

  /// Validates [fileName]/[size] for [kind]; returns a user-facing message
  /// when the file is not acceptable.
  static String? validateUpload({
    required SignUpUploadKind kind,
    required String fileName,
    required int size,
  }) {
    final dot = fileName.lastIndexOf('.');
    final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    if (kind == SignUpUploadKind.pdf) {
      if (!pdfExtensions.contains(ext)) {
        return 'Please select a PDF file (.pdf).';
      }
      if (size > maxPdfBytes) {
        return 'PDF is too large. Maximum size is 10 MB.';
      }
    } else {
      if (!imageExtensions.contains(ext)) {
        return 'Please select a JPG, JPEG, PNG or WEBP image.';
      }
      if (size > maxImageBytes) {
        return 'Image is too large. Maximum size is 5 MB.';
      }
    }
    if (size <= 0) return 'The selected file is empty.';
    return null;
  }

  /// Opens a picker for a photo or a PDF and uploads it into [key]. Returns
  /// an error message for the UI, or null when the file was uploaded or the
  /// picker was cancelled. On failure the previously uploaded file is kept.
  Future<String?> pickAndUploadFile(String key, SignUpUploadKind kind) async {
    if (!_controllers.containsKey(key) || isUploadingField(key)) return null;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions:
          kind == SignUpUploadKind.pdf ? pdfExtensions : imageExtensions,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.single;
    final Uint8List? bytes = picked.bytes ??
        (picked.path != null
            ? await io.File(picked.path!).readAsBytes()
            : null);
    if (bytes == null) return 'Unable to read the selected file.';

    final validation = validateUpload(
      kind: kind,
      fileName: picked.name,
      size: bytes.length,
    );
    if (validation != null) {
      _errorByKey[key] = validation;
      _retryByKey.remove(key);
      notifyListeners();
      return validation;
    }
    return _upload(
      key,
      _PendingSignUpUpload(bytes: bytes, fileName: picked.name, kind: kind),
    );
  }

  /// Uploads the last failed file for [key] again.
  Future<String?> retryUpload(String key) async {
    final pending = _retryByKey[key];
    if (pending == null || isUploadingField(key)) return null;
    return _upload(key, pending);
  }

  /// Removes the uploaded document for [key] before registration.
  void removeUpload(String key) {
    _controllers[key]?.clear();
    _fileNameByKey.remove(key);
    _kindByKey.remove(key);
    _errorByKey.remove(key);
    _retryByKey.remove(key);
    _progressByKey.remove(key);
    notifyListeners();
  }

  Future<String?> _upload(String key, _PendingSignUpUpload file) async {
    _uploadingByKey[key] = true;
    _errorByKey.remove(key);
    _progressByKey[key] = 0;
    _sentBytesByKey[key] = 0;
    _totalBytesByKey[key] = file.bytes.length;
    notifyListeners();

    void onProgress(int sent, int total) {
      _sentBytesByKey[key] = sent;
      _totalBytesByKey[key] = total;
      _progressByKey[key] = total <= 0 ? 0 : (sent / total).clamp(0.0, 1.0);
      notifyListeners();
    }

    try {
      final response = kIsWeb
          ? await _sendWeb(file, onProgress)
          : await _sendStreamed(file, onProgress);
      final status = response.$1;
      final body = response.$2;
      String? url;
      if (status == 200 || status == 201) {
        try {
          url = ImageUploadResponse.fromJson(
                  jsonDecode(body) as Map<String, dynamic>)
              .data
              ?.fileUrl
              ?.trim();
        } catch (_) {}
      }
      if (url == null || url.isEmpty) {
        throw Exception(status == 200 || status == 201
            ? 'The server did not return a file URL.'
            : 'Upload failed ($status).');
      }
      _controllers[key]!.text = url;
      _fileNameByKey[key] = file.fileName;
      _kindByKey[key] = file.kind;
      _retryByKey.remove(key);
      _progressByKey[key] = 1;
      return null;
    } catch (e) {
      // Keep whatever was uploaded before; offer a retry of this file.
      final message = e.toString().replaceFirst('Exception: ', '');
      _errorByKey[key] = '$message Please retry.';
      _retryByKey[key] = file;
      _progressByKey[key] = 0;
      return _errorByKey[key];
    } finally {
      _uploadingByKey[key] = false;
      notifyListeners();
    }
  }

  /// Web upload with real byte progress from XMLHttpRequest.
  Future<(int, String)> _sendWeb(
    _PendingSignUpUpload file,
    void Function(int sent, int total) onProgress,
  ) {
    final completer = Completer<(int, String)>();
    final xhr = html.HttpRequest();
    final form = html.FormData()
      ..appendBlob(
        'file',
        html.Blob([file.bytes], file.mimeType),
        file.fileName,
      );
    xhr.upload.onProgress.listen((e) {
      if (e.lengthComputable == true && e.total != null && e.total! > 0) {
        onProgress(e.loaded ?? 0, e.total!);
      }
    });
    xhr.onLoad.listen((_) {
      if (!completer.isCompleted) {
        completer.complete((xhr.status ?? 0, xhr.responseText ?? ''));
      }
    });
    xhr.onError.listen((_) {
      if (!completer.isCompleted) {
        completer.completeError(
            Exception('Network error while uploading the file.'));
      }
    });
    xhr.open('POST', ApiConstant.uploadImg);
    xhr.send(form);
    return completer.future;
  }

  /// Mobile/desktop upload with real byte progress from a streamed body.
  Future<(int, String)> _sendStreamed(
    _PendingSignUpUpload file,
    void Function(int sent, int total) onProgress,
  ) async {
    final total = file.bytes.length;
    var sent = 0;
    const chunk = 64 * 1024;
    final stream = Stream<List<int>>.fromIterable([
      for (var i = 0; i < total; i += chunk)
        file.bytes.sublist(i, i + chunk > total ? total : i + chunk),
    ]).map((data) {
      sent += data.length;
      onProgress(sent, total);
      return data;
    });
    final request = http.MultipartRequest(
        'POST', Uri.parse(ApiConstant.uploadImg))
      ..files.add(
          http.MultipartFile('file', stream, total, filename: file.fileName));
    final response = await request.send();
    return (response.statusCode, await response.stream.bytesToString());
  }

  /// Existing entry point (photo upload), kept for current callers.
  Future<void> pickAndUploadImage(String key) async {
    await pickAndUploadFile(key, SignUpUploadKind.image);
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }
}
