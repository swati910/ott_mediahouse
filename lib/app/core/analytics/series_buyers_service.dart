import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../data/models/response/series_buyers_models.dart';
import '../constant/api_constant.dart';
import '../network/api_helper.dart';

typedef SeriesBuyersHttpGet = Future<http.Response> Function(String url);

class SeriesBuyersApiException implements Exception {
  const SeriesBuyersApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Service for regular `SERIES` buyers & season/episode analytics.
///
/// Strictly separates IDs:
/// - `GET /api/contentList/getUsersByContentId` receives **only `contentId`**
///   (the `ContentList` ID of the series — NEVER a `series.id`, `seasonId`, or
///   `episodeId`).
/// - `GET /ott/series/{seriesId}/analytics/summary`,
///   `GET /ott/series/{seriesId}/season/{seasonId}/analytics`, and
///   `GET /ott/series/{seriesId}/episode/{episodeId}/analytics` receive the
///   database `seriesId`, `seasonId`, and `episodeId`.
///
/// Availability flags honestly reflect Swagger (`/ott/v2/api-docs`):
/// - No paginated Season Buyers list API exists yet.
/// - No paginated Episode Buyers list API exists yet.
/// - No Series Customer Purchase History API exists yet.
class SeriesBuyersService {
  SeriesBuyersService({SeriesBuyersHttpGet? get}) : _get = get ?? _defaultGet;

  final SeriesBuyersHttpGet _get;

  static const bool seasonBuyersListApiAvailable = false;
  static const bool episodeBuyersListApiAvailable = false;
  static const bool customerPurchaseHistoryApiAvailable = false;

  static Future<http.Response> _defaultGet(String url) async =>
      await ApiHelper().getApi(url) as http.Response;

  String _urlWithQuery(String path, Map<String, String> params) {
    final base = '${ApiConstant.baseUrl}$path';
    if (params.isEmpty) return base;
    final query = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return '$base?$query';
  }

  Future<Map<String, dynamic>> _getJsonObject(
    String url, {
    required String fallbackError,
  }) async {
    final http.Response res;
    try {
      res = await _get(url);
    } catch (_) {
      throw SeriesBuyersApiException(fallbackError);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw SeriesBuyersApiException(
        _messageForStatus(res.statusCode, fallbackError),
        statusCode: res.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map) {
        throw SeriesBuyersApiException(fallbackError,
            statusCode: res.statusCode);
      }
      final map = Map<String, dynamic>.from(decoded);
      if (map['success'] == false) {
        final msg = map['message']?.toString().trim();
        throw SeriesBuyersApiException(
          (msg == null || msg.isEmpty) ? fallbackError : msg,
          statusCode: res.statusCode,
        );
      }
      return map;
    } on SeriesBuyersApiException {
      rethrow;
    } catch (_) {
      throw SeriesBuyersApiException(fallbackError, statusCode: res.statusCode);
    }
  }

  static String _messageForStatus(int status, String fallback) {
    switch (status) {
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have permission to view buyers for this series.';
      case 404:
        return 'No records were found.';
      case 500:
      case 502:
      case 503:
        return 'Unable to load buyer details. Please try again.';
      default:
        return fallback;
    }
  }

  /// Existing ContentList buyers API (`GET /api/contentList/getUsersByContentId`)
  /// with ALL 13 Swagger-documented query params.
  ///
  /// Caller MUST pass the `ContentList` ID (`widget.content.id`), NOT
  /// `series.id`, `seasonId`, or `episodeId`.
  Future<SeriesBuyersPage> fetchSeriesBuyers({
    required int contentId,
    required SeriesBuyersFilter filter,
  }) async {
    if (contentId <= 0) {
      throw const SeriesBuyersApiException(
        'Content ID is missing for this series; buyers cannot be loaded.',
      );
    }
    final url = _urlWithQuery(
      'api/contentList/getUsersByContentId',
      filter.toContentBuyersQuery(contentId),
    );
    final body = await _getJsonObject(
      url,
      fallbackError: 'Unable to load buyer details. Please try again.',
    );
    return SeriesBuyersPage.fromResponseBody(
      body,
      fallbackPage: filter.page,
      fallbackSize: filter.size,
    );
  }

  /// Swagger declares `basePath: /ott`, and `series-analytics-controller`
  /// maps paths starting with `/ott/series/...`, so the full URL is
  /// `${ApiConstant.baseUrl}ott/series/...` (i.e. `/ott/ott/series/...`).
  String _seriesAnalyticsUrl(String subPath) => '${ApiConstant.baseUrl}$subPath';

  Future<SeriesBuyersSummary> fetchSeriesAnalyticsSummary(int seriesId) async {
    if (seriesId <= 0) {
      throw const SeriesBuyersApiException('Invalid series ID.');
    }
    final url = _seriesAnalyticsUrl('ott/series/$seriesId/analytics/summary');
    final body = await _getJsonObject(
      url,
      fallbackError: 'Unable to load series purchase summary.',
    );
    final data = body['data'];
    return SeriesBuyersSummary.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : body,
    );
  }

  /// `GET /ott/ott/series/{seriesId}/analytics/seasons`
  Future<SeriesBuyersSummary> fetchAllSeasonsAnalytics(int seriesId) async {
    if (seriesId <= 0) {
      throw const SeriesBuyersApiException('Invalid series ID.');
    }
    final url = _seriesAnalyticsUrl('ott/series/$seriesId/analytics/seasons');
    final body = await _getJsonObject(
      url,
      fallbackError: 'Unable to load seasons analytics.',
    );
    final data = body['data'];
    return SeriesBuyersSummary.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : body,
    );
  }

  /// `GET /ott/ott/series/{seriesId}/analytics/episodes`
  Future<SeriesBuyersSummary> fetchAllEpisodesAnalytics(int seriesId) async {
    if (seriesId <= 0) {
      throw const SeriesBuyersApiException('Invalid series ID.');
    }
    final url = _seriesAnalyticsUrl('ott/series/$seriesId/analytics/episodes');
    final body = await _getJsonObject(
      url,
      fallbackError: 'Unable to load episodes analytics.',
    );
    final data = body['data'];
    return SeriesBuyersSummary.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : body,
    );
  }

  /// `GET /ott/ott/series/{seriesId}/season/{seasonId}/analytics`
  Future<SeriesBuyersSummary> fetchSeasonAnalytics({
    required int seriesId,
    required int seasonId,
  }) async {
    if (seriesId <= 0 || seasonId <= 0) {
      throw const SeriesBuyersApiException('Invalid series or season ID.');
    }
    final url = _seriesAnalyticsUrl(
      'ott/series/$seriesId/season/$seasonId/analytics',
    );
    final body = await _getJsonObject(
      url,
      fallbackError: 'Unable to load season analytics.',
    );
    final data = body['data'];
    return SeriesBuyersSummary.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : body,
    );
  }

  /// `GET /ott/series/{seriesId}/episode/{episodeId}/analytics`
  Future<SeriesBuyersSummary> fetchEpisodeAnalytics({
    required int seriesId,
    required int episodeId,
  }) async {
    if (seriesId <= 0 || episodeId <= 0) {
      throw const SeriesBuyersApiException('Invalid series or episode ID.');
    }
    final url = _seriesAnalyticsUrl(
      'ott/series/$seriesId/episode/$episodeId/analytics',
    );
    final body = await _getJsonObject(
      url,
      fallbackError: 'Unable to load episode analytics.',
    );
    final data = body['data'];
    return SeriesBuyersSummary.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : body,
    );
  }
}
