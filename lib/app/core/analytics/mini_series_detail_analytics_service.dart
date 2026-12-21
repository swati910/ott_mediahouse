import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../../data/models/response/mini_series_analytics_models.dart';
import '../constant/api_constant.dart';
import '../network/api_helper.dart';

typedef MiniSeriesAnalyticsGet = Future<http.Response> Function(String url);

class MiniSeriesDetailApiException implements Exception {
  const MiniSeriesDetailApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Preset date ranges for Revenue Overview and tab filters.
enum MiniSeriesDatePreset {
  allTime('All Time'),
  today('Today'),
  last7Days('Last 7 Days'),
  last30Days('Last 30 Days'),
  thisMonth('This Month'),
  lastMonth('Last Month'),
  thisYear('This Year'),
  custom('Custom Date Range');

  const MiniSeriesDatePreset(this.label);
  final String label;
}

class MiniSeriesDateFilter {
  const MiniSeriesDateFilter({
    this.preset = MiniSeriesDatePreset.allTime,
    this.startDate,
    this.endDate,
  });

  final MiniSeriesDatePreset preset;
  final DateTime? startDate;
  final DateTime? endDate;

  static final _apiFmt = DateFormat('yyyy-MM-dd');
  static final _displayFmt = DateFormat('dd MMM yyyy');

  String? get startDateParam =>
      startDate == null ? null : _apiFmt.format(startDate!);
  String? get endDateParam => endDate == null ? null : _apiFmt.format(endDate!);

  String get displayLabel {
    if (preset == MiniSeriesDatePreset.custom &&
        startDate != null &&
        endDate != null) {
      return '${_displayFmt.format(startDate!)} - ${_displayFmt.format(endDate!)}';
    }
    return preset.label;
  }

  static MiniSeriesDateFilter fromPreset(
    MiniSeriesDatePreset preset, {
    DateTime? now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final today = _dateOnly(now ?? DateTime.now());
    switch (preset) {
      case MiniSeriesDatePreset.allTime:
        return const MiniSeriesDateFilter(preset: MiniSeriesDatePreset.allTime);
      case MiniSeriesDatePreset.today:
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: today,
          endDate: today,
        );
      case MiniSeriesDatePreset.last7Days:
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: today.subtract(const Duration(days: 6)),
          endDate: today,
        );
      case MiniSeriesDatePreset.last30Days:
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: today.subtract(const Duration(days: 29)),
          endDate: today,
        );
      case MiniSeriesDatePreset.thisMonth:
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: DateTime(today.year, today.month, 1),
          endDate: today,
        );
      case MiniSeriesDatePreset.lastMonth:
        final firstOfThisMonth = DateTime(today.year, today.month, 1);
        final lastOfPrevMonth =
            firstOfThisMonth.subtract(const Duration(days: 1));
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: DateTime(lastOfPrevMonth.year, lastOfPrevMonth.month, 1),
          endDate: lastOfPrevMonth,
        );
      case MiniSeriesDatePreset.thisYear:
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: DateTime(today.year, 1, 1),
          endDate: today,
        );
      case MiniSeriesDatePreset.custom:
        return MiniSeriesDateFilter(
          preset: preset,
          startDate: customStart == null ? null : _dateOnly(customStart),
          endDate: customEnd == null ? null : _dateOnly(customEnd),
        );
    }
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  bool operator ==(Object other) =>
      other is MiniSeriesDateFilter &&
      other.preset == preset &&
      other.startDateParam == startDateParam &&
      other.endDateParam == endDateParam;

  @override
  int get hashCode => Object.hash(preset, startDateParam, endDateParam);
}

/// Integrates all 10 endpoints under
/// `mini-series-media-house-analytics-controller` using existing `ApiConstant`
/// paths and `ApiHelper` JWT auth handling.
class MiniSeriesDetailAnalyticsService {
  MiniSeriesDetailAnalyticsService({MiniSeriesAnalyticsGet? get})
      : _get = get ?? _defaultGet;

  final MiniSeriesAnalyticsGet _get;

  static Future<http.Response> _defaultGet(String url) async =>
      await ApiHelper().getApi(url) as http.Response;

  String _withQuery(String base, Map<String, String?> params) {
    final entries = params.entries
        .where((e) => e.value != null && e.value!.trim().isNotEmpty)
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value!.trim())}')
        .toList(growable: false);
    if (entries.isEmpty) return base;
    final sep = base.contains('?') ? '&' : '?';
    return '$base$sep${entries.join('&')}';
  }

  Future<dynamic> _fetchData(String url, {required String fallbackError}) async {
    final http.Response res;
    try {
      res = await _get(url);
    } catch (_) {
      throw MiniSeriesDetailApiException(fallbackError);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw MiniSeriesDetailApiException(
        _messageForStatus(res.statusCode, fallbackError),
        statusCode: res.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map) {
        final root = Map<String, dynamic>.from(decoded);
        if (root['success'] == false) {
          final msg = root['message']?.toString().trim();
          throw MiniSeriesDetailApiException(
            (msg == null || msg.isEmpty) ? fallbackError : msg,
            statusCode: res.statusCode,
          );
        }
        return unwrapAnalyticsData(root);
      }
      return decoded;
    } on MiniSeriesDetailApiException {
      rethrow;
    } catch (_) {
      throw MiniSeriesDetailApiException(fallbackError,
          statusCode: res.statusCode);
    }
  }

  static String _messageForStatus(int status, String fallback) {
    switch (status) {
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have permission to view analytics for this Mini Series.';
      case 404:
        return 'No analytics data was found for this Mini Series.';
      case 500:
      case 502:
      case 503:
        return 'The server encountered an error. Please try again.';
      default:
        return fallback;
    }
  }

  /// 1. GET `/api/media-house/mini-series/{miniSeriesId}/revenue-summary`
  Future<MiniSeriesRevenueSummary> fetchRevenueSummary(
    int miniSeriesId, {
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
  }) async {
    final url = _withQuery(ApiConstant.miniSeriesRevenueSummary(miniSeriesId), {
      'startDate': filter.startDateParam,
      'endDate': filter.endDateParam,
    });
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load revenue summary.',
    );
    final map = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    return MiniSeriesRevenueSummary.fromJson(map);
  }

  /// 2. GET `/api/media-house/mini-series/{miniSeriesId}/revenue-chart`
  /// `groupBy` supports DAY, MONTH, or YEAR.
  Future<MiniSeriesRevenueChartData> fetchRevenueChart(
    int miniSeriesId, {
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    MiniSeriesChartGroupBy groupBy = MiniSeriesChartGroupBy.day,
  }) async {
    final url = _withQuery(ApiConstant.miniSeriesRevenueChart(miniSeriesId), {
      'startDate': filter.startDateParam,
      'endDate': filter.endDateParam,
      'groupBy': groupBy.apiValue,
    });
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load earnings trend.',
    );
    return MiniSeriesRevenueChartData.fromDynamic(data);
  }

  /// 3. GET `/api/media-house/mini-series/{miniSeriesId}/episodes/analytics`
  Future<AnalyticsPage<MiniSeriesEpisodeAnalyticsItem>> fetchEpisodeAnalytics(
    int miniSeriesId, {
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 50,
  }) async {
    final url = _withQuery(
      ApiConstant.miniSeriesEpisodeAnalytics(miniSeriesId),
      {
        'startDate': filter.startDateParam,
        'endDate': filter.endDateParam,
        'page': '$page',
        'size': '$size',
      },
    );
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load episode analytics.',
    );
    return AnalyticsPage.fromDynamic(
      data,
      MiniSeriesEpisodeAnalyticsItem.fromJson,
      listKeys: const ['content', 'items', 'episodes', 'episodeAnalytics', 'records', 'rows'],
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 4. GET `/api/media-house/mini-series/{miniSeriesId}/episodes/{episodeId}/buyers`
  Future<AnalyticsPage<MiniSeriesBuyerSummary>> fetchEpisodeBuyers(
    int miniSeriesId,
    int episodeId, {
    String? keyword,
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 20,
  }) async {
    final url = _withQuery(
      ApiConstant.miniSeriesEpisodeBuyers(miniSeriesId, episodeId),
      {
        'keyword': keyword,
        'startDate': filter.startDateParam,
        'endDate': filter.endDateParam,
        'page': '$page',
        'size': '$size',
      },
    );
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load episode buyers.',
    );
    return AnalyticsPage.fromDynamic(
      data,
      MiniSeriesBuyerSummary.fromJson,
      listKeys: const ['content', 'items', 'buyers', 'users', 'records', 'rows'],
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 5. GET `/api/media-house/mini-series/{miniSeriesId}/episodes/{episodeId}/purchases`
  Future<AnalyticsPage<MiniSeriesPurchaseRecord>> fetchEpisodePurchases(
    int miniSeriesId,
    int episodeId, {
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 20,
  }) async {
    final url = _withQuery(
      ApiConstant.miniSeriesEpisodePurchases(miniSeriesId, episodeId),
      {
        'startDate': filter.startDateParam,
        'endDate': filter.endDateParam,
        'page': '$page',
        'size': '$size',
      },
    );
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load episode purchases.',
    );
    return AnalyticsPage.fromDynamic(
      data,
      MiniSeriesPurchaseRecord.fromJson,
      listKeys: const ['content', 'items', 'purchases', 'transactions', 'records', 'rows'],
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 6. GET `/api/media-house/mini-series/{miniSeriesId}/buyers`
  Future<AnalyticsPage<MiniSeriesBuyerSummary>> fetchBuyers(
    int miniSeriesId, {
    String? keyword,
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 20,
  }) async {
    final url = _withQuery(ApiConstant.miniSeriesBuyers(miniSeriesId), {
      'keyword': keyword,
      'startDate': filter.startDateParam,
      'endDate': filter.endDateParam,
      'page': '$page',
      'size': '$size',
    });
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load buyers list.',
    );
    return AnalyticsPage.fromDynamic(
      data,
      MiniSeriesBuyerSummary.fromJson,
      listKeys: const ['content', 'items', 'buyers', 'users', 'records', 'rows'],
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 7. GET `/api/media-house/mini-series/{miniSeriesId}/buyers/{customerId}/purchase-history`
  Future<AnalyticsPage<MiniSeriesPurchaseRecord>> fetchBuyerPurchaseHistory(
    int miniSeriesId,
    int customerId, {
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 20,
  }) async {
    final url = _withQuery(
      ApiConstant.miniSeriesBuyerPurchaseHistory(miniSeriesId, customerId),
      {
        'startDate': filter.startDateParam,
        'endDate': filter.endDateParam,
        'page': '$page',
        'size': '$size',
      },
    );
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load buyer purchase history.',
    );
    return AnalyticsPage.fromDynamic(
      data,
      MiniSeriesPurchaseRecord.fromJson,
      listKeys: const [
        'content',
        'items',
        'purchases',
        'history',
        'purchaseHistory',
        'transactions',
        'records',
        'rows',
      ],
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 8. GET `/api/media-house/mini-series/{miniSeriesId}/gift-purchases`
  Future<MiniSeriesGiftPurchasesData> fetchGiftPurchases(
    int miniSeriesId, {
    String? status,
    String? keyword,
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 20,
  }) async {
    final url = _withQuery(ApiConstant.miniSeriesGiftPurchases(miniSeriesId), {
      'status': status,
      'keyword': keyword,
      'startDate': filter.startDateParam,
      'endDate': filter.endDateParam,
      'page': '$page',
      'size': '$size',
    });
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load gift purchase history.',
    );
    return MiniSeriesGiftPurchasesData.fromDynamic(
      data,
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 9. GET `/api/media-house/mini-series/{miniSeriesId}/liked-users`
  Future<AnalyticsPage<MiniSeriesLikedUser>> fetchLikedUsers(
    int miniSeriesId, {
    int? episodeId,
    String? keyword,
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
    int page = 0,
    int size = 20,
  }) async {
    final url = _withQuery(ApiConstant.miniSeriesLikedUsers(miniSeriesId), {
      'episodeId': episodeId?.toString(),
      'keyword': keyword,
      'startDate': filter.startDateParam,
      'endDate': filter.endDateParam,
      'page': '$page',
      'size': '$size',
    });
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load liked users.',
    );
    return AnalyticsPage.fromDynamic(
      data,
      MiniSeriesLikedUser.fromJson,
      listKeys: const ['content', 'items', 'likedUsers', 'likes', 'users', 'records', 'rows'],
      fallbackPage: page,
      fallbackSize: size,
    );
  }

  /// 10. GET `/api/media-house/mini-series/{miniSeriesId}/settlement-details`
  Future<MiniSeriesSettlementDetails> fetchSettlementDetails(
    int miniSeriesId, {
    MiniSeriesDateFilter filter = const MiniSeriesDateFilter(),
  }) async {
    final url = _withQuery(
      ApiConstant.miniSeriesSettlementDetails(miniSeriesId),
      {
        'startDate': filter.startDateParam,
        'endDate': filter.endDateParam,
      },
    );
    final data = await _fetchData(
      url,
      fallbackError: 'Unable to load settlement details.',
    );
    final map = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    return MiniSeriesSettlementDetails.fromJson(map);
  }
}
