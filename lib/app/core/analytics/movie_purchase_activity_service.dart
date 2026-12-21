import 'dart:convert';

import '../../../data/models/response/movie_purchase_activity.dart';
import 'movie_revenue_analytics_service.dart'
    show AnalyticsGet, AnalyticsHttpResult;
import '../network/api_helper.dart';

enum PurchaseActivityReport { directPurchases, giftPurchases, giftClaims }

/// Builds the URL (without query) of one report for [movieId] of the
/// production house [productionHouseId].
typedef ActivityEndpoint = String Function(int productionHouseId, int movieId);

/// Production House-authorized endpoints for the three reports.
///
/// PENDING BACKEND: the backend currently exposes these reports only under
/// `/ott/api/admin/movies/{movieId}/...`, which requires admin
/// authorization and must never be called from this portal. Until the
/// backend confirms Production House endpoints (authenticated production
/// house, movie-ownership check, 403/404 on foreign movies), every endpoint
/// is null and the reports are shown as unavailable without any request.
/// Fill in [productionHouse] with the confirmed paths once available.
class PurchaseActivityEndpoints {
  final ActivityEndpoint? directPurchases;
  final ActivityEndpoint? giftPurchases;
  final ActivityEndpoint? giftClaims;

  const PurchaseActivityEndpoints({
    this.directPurchases,
    this.giftPurchases,
    this.giftClaims,
  });

  static const productionHouse = PurchaseActivityEndpoints();

  ActivityEndpoint? forReport(PurchaseActivityReport report) =>
      switch (report) {
        PurchaseActivityReport.directPurchases => directPurchases,
        PurchaseActivityReport.giftPurchases => giftPurchases,
        PurchaseActivityReport.giftClaims => giftClaims,
      };
}

/// Filters and paging for one report request. Only the documented query
/// parameters are sent: page, size, search, purchaserId, status, fromDate,
/// toDate.
class ActivityQuery {
  static const int defaultSize = 20;
  static const int maxSize = 200;

  final int page;
  final int size;
  final String? search;
  final String? status;
  final String? purchaserId;

  /// yyyy-MM-dd
  final String? fromDate;
  final String? toDate;

  const ActivityQuery({
    this.page = 0,
    this.size = defaultSize,
    this.search,
    this.status,
    this.purchaserId,
    this.fromDate,
    this.toDate,
  });

  ActivityQuery copyWith({int? page, int? size}) => ActivityQuery(
        page: page ?? this.page,
        size: size ?? this.size,
        search: search,
        status: status,
        purchaserId: purchaserId,
        fromDate: fromDate,
        toDate: toDate,
      );

  Map<String, String> toParams(PurchaseActivityReport report) {
    String? clean(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();
    return {
      'page': '${page < 0 ? 0 : page}',
      'size': '${size.clamp(1, maxSize)}',
      if (clean(search) != null) 'search': clean(search)!,
      if (clean(status) != null) 'status': clean(status)!,
      // Purchaser ID only filters the gift reports.
      if (report != PurchaseActivityReport.directPurchases &&
          clean(purchaserId) != null)
        'purchaserId': clean(purchaserId)!,
      if (clean(fromDate) != null) 'fromDate': clean(fromDate)!,
      if (clean(toDate) != null) 'toDate': clean(toDate)!,
    };
  }
}

enum ActivityResultKind { success, unavailable, failure }

class ActivityResult<T> {
  final ActivityResultKind kind;
  final ActivityPage<T>? page;
  final String? error;

  const ActivityResult._(this.kind, this.page, this.error);
  const ActivityResult.success(ActivityPage<T> page)
      : this._(ActivityResultKind.success, page, null);
  const ActivityResult.unavailable()
      : this._(ActivityResultKind.unavailable, null, null);
  const ActivityResult.failure(String message)
      : this._(ActivityResultKind.failure, null, message);
}

class MoviePurchaseActivityService {
  MoviePurchaseActivityService({
    this.endpoints = PurchaseActivityEndpoints.productionHouse,
    AnalyticsGet? get,
  }) : _get = get ?? _defaultGet;

  final PurchaseActivityEndpoints endpoints;
  final AnalyticsGet _get;

  static Future<AnalyticsHttpResult> _defaultGet(String url) async {
    final response = await ApiHelper().getApi(url);
    return AnalyticsHttpResult(
        response.statusCode as int, response.body as String);
  }

  bool isAvailable(PurchaseActivityReport report) =>
      endpoints.forReport(report) != null;

  Future<ActivityResult<DirectPurchaseRecord>> directPurchases(
          int productionHouseId, int movieId, ActivityQuery query) =>
      _fetch(PurchaseActivityReport.directPurchases, productionHouseId, movieId,
          query, DirectPurchaseRecord.fromJson);

  Future<ActivityResult<GiftPurchaseBatch>> giftPurchases(
          int productionHouseId, int movieId, ActivityQuery query) =>
      _fetch(PurchaseActivityReport.giftPurchases, productionHouseId, movieId,
          query, GiftPurchaseBatch.fromJson);

  /// Claims come back as purchase batches with nested recipients; flatten
  /// them with [GiftClaimRow.flatten] for display.
  Future<ActivityResult<GiftPurchaseBatch>> giftClaims(
          int productionHouseId, int movieId, ActivityQuery query) =>
      _fetch(PurchaseActivityReport.giftClaims, productionHouseId, movieId,
          query, GiftPurchaseBatch.fromJson);

  Future<ActivityResult<T>> _fetch<T>(
    PurchaseActivityReport report,
    int productionHouseId,
    int movieId,
    ActivityQuery query,
    T Function(Map<String, dynamic>) parse,
  ) async {
    final endpoint = endpoints.forReport(report);
    if (endpoint == null) return const ActivityResult.unavailable();
    final base = Uri.parse(endpoint(productionHouseId, movieId));
    final url = base.replace(queryParameters: {
      ...base.queryParameters,
      ...query.toParams(report),
    }).toString();
    try {
      final res = await _get(url);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return ActivityResult.failure(_messageFor(res.statusCode));
      }
      final body = json.decode(res.body);
      if (body is! Map) {
        return const ActivityResult.failure(
            'Unexpected response from the server.');
      }
      final map = Map<String, dynamic>.from(body);
      if (map['success'] == false) {
        return ActivityResult.failure(
            map['message']?.toString() ?? 'Unable to load this report.');
      }
      return ActivityResult.success(ActivityPage.fromResponseBody(
        map,
        parse,
        requestedPage: query.page,
        requestedSize: query.size.clamp(1, ActivityQuery.maxSize),
      ));
    } catch (_) {
      return const ActivityResult.failure(
          'Unable to load this report. Please try again.');
    }
  }

  static String _messageFor(int status) => switch (status) {
        401 => 'Your session has expired. Please sign in again.',
        403 => 'You do not have access to this movie\'s purchase records.',
        404 => 'This movie was not found for your production house.',
        >= 500 => 'The server could not load this report. Please try again.',
        _ => 'Unable to load this report.',
      };
}
