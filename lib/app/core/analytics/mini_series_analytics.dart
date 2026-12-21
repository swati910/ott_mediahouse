import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constant/api_constant.dart';
import '../network/api_helper.dart';

/// Totals across all of a production house's Mini Series.
///
/// A `null` metric means the backend response does not carry that value at
/// all (no item had the field), so the UI must show "Not available" rather
/// than 0.
class MiniSeriesAnalyticsTotals {
  const MiniSeriesAnalyticsTotals({
    required this.seriesCount,
    this.views,
    this.likes,
    this.purchases,
  });

  final int seriesCount;
  final int? views;
  final int? likes;
  final int? purchases;

  static const empty = MiniSeriesAnalyticsTotals(seriesCount: 0);
}

class MiniSeriesAnalyticsException implements Exception {
  const MiniSeriesAnalyticsException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef MiniSeriesGet = Future<http.Response> Function(String url);

/// Sums Mini Series views / likes / purchases for one production house using
/// the existing Production House list API that the Mini Series page uses:
/// `GET api/v2/shorts/by-media-house/{id}` (falls back to the legacy
/// `GET api/shortsMaster/by-mediahouse/{id}` if v2 fails, like
/// `ShortProvider.fetchShorts`). Every page is fetched.
///
/// Field names per item (`ShortModel` / swagger `ShortMasterRequestDto`):
/// `viewCount`, `likeCount`. The list API has no purchase count today; a few
/// plausible purchase-count keys are read tolerantly so the card lights up if
/// the backend adds one, otherwise purchases stay `null` (not faked).
class MiniSeriesAnalyticsService {
  MiniSeriesAnalyticsService({MiniSeriesGet? get, this.pageSize = 50})
      : _get = get ?? _defaultGet;

  final MiniSeriesGet _get;
  final int pageSize;

  /// Safety cap so a backend that never reports the last page cannot loop.
  static const int maxPages = 200;

  static const viewKeys = ['viewCount', 'views', 'totalViews'];
  static const likeKeys = ['likeCount', 'likes', 'totalLikes'];
  static const purchaseKeys = [
    'purchaseCount',
    'totalPurchases',
    'totalPurchaseCount',
    'purchasesCount',
    'salesCount',
    'totalSales',
  ];

  static Future<http.Response> _defaultGet(String url) async =>
      await ApiHelper().getApi(url) as http.Response;

  Future<MiniSeriesAnalyticsTotals> fetchTotals(int mediaHouseId) async {
    List<Map<String, dynamic>> items;
    try {
      items = await _fetchAll((page) => ApiConstant.shortsByMediaHouse(
          mediaHouseId,
          page: page,
          size: pageSize));
    } on MiniSeriesAnalyticsException {
      items = await _fetchAll((page) =>
          ApiConstant.shortsMaster(mediaHouseId, page: page, size: pageSize));
    }
    return sumItems(items);
  }

  Future<List<Map<String, dynamic>>> _fetchAll(
      String Function(int page) urlFor) async {
    final byKey = <Object, Map<String, dynamic>>{};
    var page = 0;
    while (page < maxPages) {
      final pageData = await _fetchPage(urlFor(page));
      final items = pageData.items;
      for (var i = 0; i < items.length; i++) {
        final id = items[i]['id'];
        byKey[id ?? 'p${page}_$i'] = items[i];
      }
      if (items.isEmpty || !pageData.hasMore(page, pageSize)) break;
      page++;
    }
    return byKey.values.toList();
  }

  Future<_Page> _fetchPage(String url) async {
    final http.Response res;
    try {
      res = await _get(url);
    } catch (_) {
      throw const MiniSeriesAnalyticsException(
          'Unable to load Mini Series analytics.');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw MiniSeriesAnalyticsException(
          'Unable to load Mini Series analytics (HTTP ${res.statusCode}).');
    }
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map) throw const FormatException();
      if (decoded['success'] == false) throw const FormatException();
      return _Page.fromJson(decoded['data']);
    } catch (_) {
      throw const MiniSeriesAnalyticsException(
          'Unable to read Mini Series analytics.');
    }
  }

  /// Sums the metrics over [items]. A metric is `null` only when no item
  /// carries it.
  static MiniSeriesAnalyticsTotals sumItems(List<Map<String, dynamic>> items) {
    int? sum(List<String> keys) {
      int? total;
      for (final item in items) {
        final value = _readCount(item, keys);
        if (value != null) total = (total ?? 0) + value;
      }
      return total;
    }

    return MiniSeriesAnalyticsTotals(
      seriesCount: items.length,
      views: sum(viewKeys),
      likes: sum(likeKeys),
      purchases: sum(purchaseKeys),
    );
  }

  static int? _readCount(Map<String, dynamic> item, List<String> keys) {
    for (final key in keys) {
      final value = item[key];
      if (value is num) return value.toInt();
      if (value is String) {
        final parsed = num.tryParse(value.trim());
        if (parsed != null) return parsed.toInt();
      }
    }
    return null;
  }
}

class _Page {
  _Page(this.items, {this.totalPages, this.hasNext, this.currentPage});

  final List<Map<String, dynamic>> items;
  final int? totalPages;
  final bool? hasNext;
  final int? currentPage;

  factory _Page.fromJson(dynamic data) {
    if (data == null) return _Page(const []);
    if (data is List) return _Page(_maps(data), hasNext: false);
    if (data is! Map) throw const FormatException();
    final list = data['miniSeries'] ?? data['content'] ?? data['items'];
    return _Page(
      list is List ? _maps(list) : const [],
      totalPages: _int(data['totalPages']),
      hasNext: data['hasNext'] is bool ? data['hasNext'] as bool : null,
      currentPage: _int(data['currentPage']),
    );
  }

  bool hasMore(int requestedPage, int pageSize) {
    if (hasNext != null) return hasNext!;
    if (totalPages != null) {
      return (currentPage ?? requestedPage) + 1 < totalPages!;
    }
    // No paging info: assume more only if the page came back full.
    return items.length >= pageSize;
  }

  static List<Map<String, dynamic>> _maps(List list) => [
        for (final e in list)
          if (e is Map) Map<String, dynamic>.from(e),
      ];

  static int? _int(dynamic v) =>
      v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
}
