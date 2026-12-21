import 'dart:async';
import 'dart:convert';

import '../../../data/models/response/content_transaction.dart';
import '../constant/api_constant.dart';
import '../network/api_helper.dart';

/// Outcome of a transaction request: a list, or a user-facing error.
class ContentTransactionsResult {
  const ContentTransactionsResult.success(this.items) : error = null;
  const ContentTransactionsResult.failure(String this.error) : items = const [];

  final List<ContentTransaction> items;
  final String? error;

  bool get hasError => error != null;
}

/// Read-only access to the purchase transactions of one content.
///
/// Reuses the existing Production House endpoint
/// `GET api/v2/user/movie-transactions-by-media-house/{mediaHouseId}`
/// ([ApiConstant.movieTransactionsByMediaHouse], also used by the dashboard
/// and wallet). That endpoint has no content filter and (per the API docs)
/// only `startDate` / `endDate` query parameters, so the records are filtered
/// to [contentId] on the client and paginated by the caller. No admin
/// endpoint is ever called.
class ContentTransactionsService {
  ContentTransactionsService({ApiHelper? api}) : _api = api ?? ApiHelper();

  final ApiHelper _api;

  Future<ContentTransactionsResult> fetchForContent({
    required int productionHouseId,
    required int contentId,
    String? startDate,
    String? endDate,
  }) async {
    if (productionHouseId <= 0 || contentId <= 0) {
      return const ContentTransactionsResult.failure(
          'Content or production house not found.');
    }
    try {
      final response =
          await _api.getApi(ApiConstant.movieTransactionsByMediaHouse(
        productionHouseId,
        startDate: startDate,
        endDate: endDate,
      ));
      final int status = response.statusCode as int;
      dynamic body;
      try {
        body = jsonDecode(response.body as String);
      } on FormatException {
        body = null;
      }
      if (status == 401 || status == 403) {
        return const ContentTransactionsResult.failure(
            'You do not have access to these transactions. Please sign in again.');
      }
      if (status != 200 || (body is Map && (body['success'] == false))) {
        final message = body is Map ? body['message']?.toString() : null;
        return ContentTransactionsResult.failure(
          (message != null && message.trim().isNotEmpty)
              ? message.trim()
              : 'Unable to load transactions (HTTP $status).',
        );
      }
      if (body == null) {
        return const ContentTransactionsResult.failure(
            'The server returned an invalid transaction response.');
      }
      final items =
          filterForContent(ContentTransaction.listFromBody(body), contentId);
      return ContentTransactionsResult.success(items);
    } on TimeoutException {
      return const ContentTransactionsResult.failure(
          'The request timed out. Please retry.');
    } catch (_) {
      return const ContentTransactionsResult.failure(
          'Unable to load transactions. Check your connection and retry.');
    }
  }

  /// Keeps the records of [contentId] only, newest first.
  static List<ContentTransaction> filterForContent(
      List<ContentTransaction> all, int contentId) {
    final list = all.where((t) => t.contentId == contentId).toList();
    list.sort((a, b) {
      final ad = a.date, bd = b.date;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });
    return list;
  }
}
