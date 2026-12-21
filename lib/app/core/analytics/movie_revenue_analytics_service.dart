import 'dart:convert';

import '../../../data/models/response/allContentResponse.dart';
import '../../../data/models/response/movie_revenue_summary.dart';
import '../../../domain/entities/content.dart';
import '../constant/api_constant.dart';
import '../content/content_type.dart';
import '../network/api_helper.dart';

/// Minimal HTTP result the service needs (status + body), so tests can
/// substitute responses without a network.
class AnalyticsHttpResult {
  final int statusCode;
  final String body;
  const AnalyticsHttpResult(this.statusCode, this.body);
}

typedef AnalyticsGet = Future<AnalyticsHttpResult> Function(String url);

/// Outcome of a revenue request: either a summary or a user-facing error.
class MovieRevenueResult {
  final MovieRevenueSummary? summary;
  final String? error;
  const MovieRevenueResult.success(MovieRevenueSummary this.summary)
      : error = null;
  const MovieRevenueResult.failure(String this.error) : summary = null;
}

/// Data access for the Production House Movie Analytics screen.
///
/// Only Production House-scoped endpoints are used: the production house ID
/// always comes from the logged-in session (never from user input), and the
/// backend validates that the content belongs to it.
class MovieRevenueAnalyticsService {
  MovieRevenueAnalyticsService({AnalyticsGet? get}) : _get = get ?? _defaultGet;

  final AnalyticsGet _get;

  static Future<AnalyticsHttpResult> _defaultGet(String url) async {
    final response = await ApiHelper().getApi(url);
    return AnalyticsHttpResult(
        response.statusCode as int, response.body as String);
  }

  /// Movie-like content types listed in the movie dropdown.
  static const movieTypes = [
    ContentTypeValue.movie,
    ContentTypeValue.shortFilm
  ];

  static const int _pageSize = 100;

  /// The production house's own movies and short films (all approval
  /// statuses), deduplicated by ID and sorted by title.
  Future<List<Content>> fetchOwnMovies(int productionHouseId) async {
    final byId = <int, Content>{};
    for (final type in movieTypes) {
      var page = 0;
      var totalPages = 1;
      do {
        final url = ApiConstant.filterAdvancedContent(
          mediaHouseId: productionHouseId,
          type: type,
          approvalStatus: 'ALL',
          page: page,
          size: _pageSize,
        );
        final res = await _get(url);
        if (res.statusCode == 404) break;
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw MovieAnalyticsException(_messageForStatus(res.statusCode,
              fallback: 'Unable to load your movies.'));
        }
        final parsed = AllContentResponse.fromJson(
            json.decode(res.body) as Map<String, dynamic>);
        for (final content in parsed.data?.contentList ?? const <Content>[]) {
          final id = content.id;
          if (id != null && id > 0) byId[id] = content;
        }
        totalPages = parsed.data?.totalPages ?? 1;
        page++;
      } while (page < totalPages);
    }
    final movies = byId.values.toList()
      ..sort((a, b) => (a.title ?? '')
          .toLowerCase()
          .compareTo((b.title ?? '').toLowerCase()));
    return movies;
  }

  /// Revenue summary for [contentId], optionally limited to
  /// [fromDate]..[toDate] (yyyy-MM-dd). No dates = all-time revenue.
  Future<MovieRevenueResult> fetchRevenue({
    required int productionHouseId,
    required int contentId,
    String? fromDate,
    String? toDate,
  }) async {
    final url = ApiConstant.contentRevenueBreakdown(
      productionHouseId,
      contentId: contentId,
      fromDate: fromDate,
      toDate: toDate,
    );
    try {
      final res = await _get(url);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return MovieRevenueResult.failure(_messageForStatus(res.statusCode,
            fallback: 'Unable to load revenue for this movie.'));
      }
      final body = json.decode(res.body);
      if (body is! Map) {
        return const MovieRevenueResult.failure(
            'Unexpected revenue response from the server.');
      }
      final map = Map<String, dynamic>.from(body);
      if (map['success'] == false) {
        return MovieRevenueResult.failure(map['message']?.toString() ??
            'Unable to load revenue for this movie.');
      }
      return MovieRevenueResult.success(
          MovieRevenueSummary.fromResponseBody(map));
    } catch (_) {
      return const MovieRevenueResult.failure(
          'Unable to load revenue for this movie. Please try again.');
    }
  }

  static String _messageForStatus(int status, {required String fallback}) {
    switch (status) {
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have access to this content\'s revenue.';
      case 404:
        return 'No revenue data was found for this movie.';
      default:
        return fallback;
    }
  }
}

class MovieAnalyticsException implements Exception {
  final String message;
  MovieAnalyticsException(this.message);
  @override
  String toString() => message;
}
