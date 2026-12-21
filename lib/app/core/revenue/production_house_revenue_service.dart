import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models/response/production_house_revenue.dart';
import '../auth/auth_service.dart';
import '../constant/api_constant.dart';
import '../constant/prefrense_constant.dart';
import '../network/api_helper.dart';
import '../utils/sharepreferences.dart';

/// Performs an authenticated GET and returns the raw response.
typedef RevenueHttpGet = Future<http.Response> Function(String url);

/// Returns the logged-in production house's id, or null without a session.
typedef SessionProductionHouseIdLoader = Future<int?> Function();

enum RevenueErrorKind { session, ownership, http, network, timeout, invalid }

/// Error from the revenue service, with a user-facing [message].
class ProductionHouseRevenueException implements Exception {
  ProductionHouseRevenueException(
    this.message, {
    required this.kind,
    this.statusCode,
  });

  final String message;
  final RevenueErrorKind kind;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Revenue reports for the logged-in production house.
///
/// Security model (defence in depth; the backend must still enforce
/// ownership from the JWT):
/// * The production house id is read by this service from the session —
///   callers cannot pass one. Without a session id no request is made.
/// * Responses are checked: any group or content row that belongs to a
///   different production house causes the whole response to be discarded.
/// * Only Production House figures are parsed (see
///   production_house_revenue.dart); platform / promoter figures are never
///   read.
class ProductionHouseRevenueService {
  ProductionHouseRevenueService({
    RevenueHttpGet? get,
    SessionProductionHouseIdLoader? sessionIdLoader,
  })  : _get = get ?? defaultGet,
        _sessionIdLoader = sessionIdLoader ?? _sessionProductionHouseId;

  /// Revenue reports aggregate many records; allow more than ApiHelper's
  /// 10 s default before treating the request as failed.
  static const Duration requestTimeout = Duration(seconds: 60);

  static const String foreignDataMessage =
      'This report contained data for another production house and was not displayed.';
  static const String noSessionMessage =
      'Production house not found in your session. Please sign in again.';

  final RevenueHttpGet _get;
  final SessionProductionHouseIdLoader _sessionIdLoader;

  static Future<int?> _sessionProductionHouseId() async {
    try {
      final mediaHouse = await LocalSharePreferences().getMediaHouse();
      return mediaHouse?.id;
    } catch (_) {
      return null;
    }
  }

  /// GET with the app's auth headers and a 60 s timeout. A 401 is handed to
  /// [ApiHelper.getApi], which refreshes the token once and retries (or logs
  /// out), so session handling matches the rest of the portal without
  /// changing ApiHelper itself.
  static Future<http.Response> defaultGet(String url) async {
    final headers = {
      // Same Accept header as the Admin Portal's ApiHelper.
      'accept': '*/*',
      ...await AuthService.authHeaders(),
    };
    _debugRequest('GET', url, headers);
    final response = await http
        .get(Uri.parse(url), headers: headers)
        .timeout(requestTimeout);
    if (response.statusCode == 401) {
      return await ApiHelper().getApi(url) as http.Response;
    }
    return response;
  }

  static String apiDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Builds the URL with only the parameters that are set.
  static String buildUrl(String base, Map<String, Object?> params) {
    final query = <String, String>{};
    params.forEach((k, v) {
      if (v == null) return;
      final s = v is DateTime ? apiDate(v) : v.toString().trim();
      if (s.isNotEmpty) query[k] = s;
    });
    final uri = Uri.parse(base);
    return (query.isEmpty ? uri : uri.replace(queryParameters: query))
        .toString();
  }

  Future<int> _requireSessionId() async {
    final id = await _sessionIdLoader();
    if (id == null || id <= 0) {
      throw ProductionHouseRevenueException(noSessionMessage,
          kind: RevenueErrorKind.session);
    }
    return id;
  }

  static String? _validContentType(String? type) {
    if (type == null || type.trim().isEmpty) return null;
    final t = type.trim().toUpperCase();
    if (!RevenueContentType.values.contains(t)) {
      throw ProductionHouseRevenueException('Unsupported content type "$type".',
          kind: RevenueErrorKind.invalid);
    }
    return t;
  }

  /// GET api/admin/revenue/by-production-house
  ///   `?fromDate&toDate&productionHouseId={session id}&contentType`
  Future<ProductionHouseRevenueReport> fetchReport({
    DateTime? fromDate,
    DateTime? toDate,
    String? contentType,
  }) async {
    final sessionId = await _requireSessionId();
    final type = _validContentType(contentType);
    final body = await _getJson(
      'Revenue by Production House',
      ApiConstant.revenueByProductionHouse,
      {
        'fromDate': fromDate,
        'toDate': toDate,
        'productionHouseId': sessionId,
        'contentType': type,
      },
    );
    return verifyReport(PhRevenueRawReport.fromJson(body), sessionId);
  }

  /// Keeps only the session production house's group. Throws when the
  /// response contains any group or row of another production house.
  static ProductionHouseRevenueReport verifyReport(
    PhRevenueRawReport raw,
    int sessionId,
  ) {
    bool foreign(int? id) => id != null && id != sessionId;
    for (final group in raw.groups) {
      if (foreign(group.productionHouseId) ||
          group.content.any((r) => foreign(r.productionHouseId))) {
        throw ProductionHouseRevenueException(foreignDataMessage,
            kind: RevenueErrorKind.ownership);
      }
    }

    final own = raw.groups.where((g) => g.productionHouseId == sessionId);
    final PhRevenueGroup? group;
    if (own.isNotEmpty) {
      if (own.length > 1) {
        throw ProductionHouseRevenueException(
            'The revenue report could not be verified. Please try again.',
            kind: RevenueErrorKind.invalid);
      }
      group = own.single;
    } else if (raw.groups.length == 1) {
      // A single group without an id (a non-null id would have been
      // rejected above unless it matched).
      group = raw.groups.single;
    } else if (raw.groups.isEmpty) {
      group = null;
    } else {
      // Several groups without ids: ownership cannot be established.
      throw ProductionHouseRevenueException(
          'The revenue report could not be verified. Please try again.',
          kind: RevenueErrorKind.invalid);
    }

    return ProductionHouseRevenueReport(
      productionHouseId: sessionId,
      productionHouseName: group?.productionHouse,
      fromDate: raw.fromDate,
      toDate: raw.toDate,
      currency: raw.currency ?? group?.summary.currency,
      summary: group?.summary ?? const PhRevenueFigures(),
      content: group?.content ?? const [],
    );
  }

  /// GET api/admin/revenue/by-content-type
  ///   `?fromDate&toDate&contentType&productionHouseId={session id}`
  ///
  /// Content-type-wise revenue of the logged-in production house. Without a
  /// [contentType] the backend returns one group per type.
  Future<ProductionHouseRevenueReport> fetchByContentType({
    DateTime? fromDate,
    DateTime? toDate,
    String? contentType,
  }) async {
    final sessionId = await _requireSessionId();
    final type = _validContentType(contentType);
    final body = await _getJson(
      'Revenue by Content Type',
      ApiConstant.revenueByContentType,
      {
        'fromDate': fromDate,
        'toDate': toDate,
        'contentType': type,
        'productionHouseId': sessionId,
      },
    );
    return verifyTypeReport(PhRevenueTypeRawReport.fromJson(body), sessionId,
        requestedType: type);
  }

  /// Keeps only the session production house's figures and rows of each
  /// content-type group. Throws when anything belongs to another house.
  static ProductionHouseRevenueReport verifyTypeReport(
    PhRevenueTypeRawReport raw,
    int sessionId, {
    String? requestedType,
  }) {
    bool foreign(int? id) => id != null && id != sessionId;
    const unverifiable =
        'The revenue report could not be verified. Please try again.';

    final rows = <PhRevenueContentRow>[];
    final typeSummaries = <PhRevenueTypeSummary>[];
    String? houseName;

    for (final group in raw.groups) {
      final type = RevenueContentType.fromCategory(group.contentType);
      if (requestedType != null && type != null && type != requestedType) {
        // A group of a type that was not asked for: ignore it.
        continue;
      }
      if (group.productionHouses.any((h) =>
              foreign(h.productionHouseId) ||
              h.content.any((r) => foreign(r.productionHouseId))) ||
          group.content.any((r) => foreign(r.productionHouseId))) {
        throw ProductionHouseRevenueException(foreignDataMessage,
            kind: RevenueErrorKind.ownership);
      }

      PhRevenueFigures? ownSummary;
      final houseEntries = group.productionHouses;
      if (houseEntries.isNotEmpty) {
        final own =
            houseEntries.where((h) => h.productionHouseId == sessionId).toList();
        final PhRevenueGroup entry;
        if (own.length == 1) {
          entry = own.single;
        } else if (own.isEmpty && houseEntries.length == 1) {
          entry = houseEntries.single; // single entry without an id
        } else {
          throw ProductionHouseRevenueException(unverifiable,
              kind: RevenueErrorKind.invalid);
        }
        ownSummary = entry.summary;
        houseName ??= entry.productionHouse;
        rows.addAll(entry.content.map((r) => r.withGroupContentType(type)));
      } else {
        // No production-house level: the group's own summary is shown only
        // when every row is verifiably this house's.
        if (group.content.isNotEmpty &&
            group.content.every((r) => r.productionHouseId == sessionId)) {
          ownSummary = group.summary;
        }
      }
      rows.addAll(group.content.map((r) => r.withGroupContentType(type)));
      if (type != null && ownSummary != null) {
        typeSummaries.add(
            PhRevenueTypeSummary(contentType: type, figures: ownSummary));
      }
    }

    // A single content type selected: its figures are the page summary.
    final summary = requestedType != null && typeSummaries.length == 1
        ? typeSummaries.single.figures
        : const PhRevenueFigures();

    return ProductionHouseRevenueReport(
      productionHouseId: sessionId,
      productionHouseName: houseName,
      fromDate: raw.fromDate,
      toDate: raw.toDate,
      currency: raw.currency ?? summary.currency,
      summary: summary,
      content: rows,
      typeSummaries: typeSummaries,
      source: RevenueReportSource.byContentType,
    );
  }

  /// GET api/admin/revenue/by-content/{contentId}?contentType&fromDate&toDate
  ///
  /// Content IDs are unique only within a type, so [contentType] is required.
  Future<PhRevenueContentRow> fetchContent({
    required int contentId,
    required String contentType,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final sessionId = await _requireSessionId();
    final type = _validContentType(contentType);
    if (type == null) {
      throw ProductionHouseRevenueException('A content type is required.',
          kind: RevenueErrorKind.invalid);
    }
    final body = await _getJson(
      'Revenue by Individual Content',
      ApiConstant.revenueByContent(contentId),
      {'contentType': type, 'fromDate': fromDate, 'toDate': toDate},
    );
    final row = PhRevenueContentRow.fromJson(unwrapRevenuePayload(body));
    return verifyContentRow(row, sessionId: sessionId, contentId: contentId);
  }

  static PhRevenueContentRow verifyContentRow(
    PhRevenueContentRow row, {
    required int sessionId,
    required int contentId,
  }) {
    if (row.productionHouseId != null && row.productionHouseId != sessionId) {
      throw ProductionHouseRevenueException(foreignDataMessage,
          kind: RevenueErrorKind.ownership);
    }
    if (row.contentId != null && row.contentId != contentId) {
      throw ProductionHouseRevenueException(
          'The server returned revenue for a different content.',
          kind: RevenueErrorKind.invalid);
    }
    if (row.contentId == null && !row.figures.hasAnyValue) {
      throw ProductionHouseRevenueException(
          'No revenue data was returned for this content.',
          kind: RevenueErrorKind.invalid);
    }
    return row;
  }

  /// Temporary request diagnostics (debug builds only). The token is never
  /// printed: only its presence, scheme and length.
  static void _debugRequest(
      String method, String url, Map<String, String> headers) {
    if (!kDebugMode) return;
    final uri = Uri.parse(url);
    final masked = {
      for (final e in headers.entries)
        e.key: e.key.toLowerCase() == 'authorization'
            ? maskAuthorization(e.value)
            : e.value,
    };
    debugPrint('[Revenue] $method ${uri.replace(query: '')}');
    debugPrint('[Revenue] query: ${uri.queryParameters}');
    debugPrint('[Revenue] headers: $masked'
        '${headers.keys.any((k) => k.toLowerCase() == 'authorization') ? '' : ' (NO Authorization header — not signed in?)'}');
  }

  /// `Bearer <token>` → `Bearer ***(<length> chars)`.
  @visibleForTesting
  static String maskAuthorization(String value) {
    final parts = value.trim().split(RegExp(r'\s+'));
    final scheme = parts.length > 1 ? parts.first : '';
    final token = parts.length > 1 ? parts.sublist(1).join(' ') : parts.first;
    return '${scheme.isEmpty ? '' : '$scheme '}***(${token.length} chars)';
  }

  static void _debugResponse(String apiName, http.Response response) {
    if (!kDebugMode) return;
    final body = response.body;
    debugPrint('[Revenue] $apiName → HTTP ${response.statusCode}');
    debugPrint('[Revenue] body: '
        '${body.length > 1500 ? '${body.substring(0, 1500)}… (${body.length} chars)' : body}');
  }

  /// On 403, log which roles the signed-in account has (role names only),
  /// so the backend team can see why the request was refused.
  static Future<void> _debugForbidden(String apiName) async {
    if (!kDebugMode) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final roles = prefs.getString(SharedPreferencesConstant.role);
      debugPrint('[Revenue] $apiName refused (403) for the signed-in '
          'production house account; stored roles: ${roles ?? 'none'}. '
          'The token was accepted (a missing/invalid token returns 401), so '
          'the server\'s role/permission rule denied this account.');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _getJson(
    String apiName,
    String base,
    Map<String, Object?> params,
  ) async {
    final url = buildUrl(base, params);
    debugPrint('[Revenue] GET $apiName: $url');

    final http.Response response;
    try {
      response = await _get(url);
    } on TimeoutException {
      debugPrint('[Revenue] $apiName timed out');
      throw ProductionHouseRevenueException(
          'The revenue report took too long to load. Please try again or narrow the date range.',
          kind: RevenueErrorKind.timeout);
    } catch (e) {
      debugPrint('[Revenue] $apiName network error: ${e.runtimeType}: $e');
      throw ProductionHouseRevenueException(
          'Network error. Please check your connection and try again.',
          kind: RevenueErrorKind.network);
    }
    _debugResponse(apiName, response);
    if (response.statusCode == 403) await _debugForbidden(apiName);

    dynamic decoded;
    try {
      decoded = response.body.trim().isEmpty ? null : jsonDecode(response.body);
    } catch (e) {
      debugPrint('[Revenue] $apiName response is not JSON: ${e.runtimeType}');
      decoded = null;
    }
    final body = decoded is Map ? Map<String, dynamic>.from(decoded) : null;

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProductionHouseRevenueException(
        statusMessage(response.statusCode, backendMessageOf(decoded)),
        kind: RevenueErrorKind.http,
        statusCode: response.statusCode,
      );
    }
    if (body == null) {
      throw ProductionHouseRevenueException(
          'The server returned an empty or invalid response.',
          kind: RevenueErrorKind.invalid,
          statusCode: response.statusCode);
    }
    if (body['success'] == false) {
      throw ProductionHouseRevenueException(
          backendMessageOf(body) ?? 'The revenue report could not be loaded.',
          kind: RevenueErrorKind.http,
          statusCode: response.statusCode);
    }
    return body;
  }

  /// Backend `message` / `error` text, if any.
  static String? backendMessageOf(dynamic decoded) {
    if (decoded is String) {
      final t = decoded.trim();
      return t.isEmpty ? null : t;
    }
    if (decoded is! Map) return null;
    for (final key in const ['message', 'error', 'detail']) {
      final t = decoded[key]?.toString().trim();
      if (t != null && t.isNotEmpty && t != 'null') return t;
    }
    return null;
  }

  static String statusMessage(int status, String? serverMessage) {
    final detail = (serverMessage != null && serverMessage.trim().isNotEmpty)
        ? ' (${serverMessage.trim()})'
        : '';
    switch (status) {
      case 400:
        return 'Invalid filter or date range$detail.';
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'Access denied (HTTP 403): the server does not allow this '
            'production house account to use this revenue report$detail. '
            'Please contact Filmytell support.';
      case 404:
        return 'No revenue data was found$detail.';
      case 500:
      case 502:
      case 503:
      case 504:
        return 'The revenue server had a problem (HTTP $status)$detail. '
            'Please try again later.';
      default:
        return 'Failed to load the revenue report (HTTP $status)$detail.';
    }
  }
}
