import 'package:flutter/foundation.dart';

import '../../../../data/models/response/production_house_revenue.dart';
import '../../../core/revenue/production_house_revenue_service.dart';

/// Revenue Management filters. There is deliberately no production house
/// field: the service always uses the logged-in session's id.
@immutable
class RevenueFilterValues {
  const RevenueFilterValues({
    this.fromDate,
    this.toDate,
    this.contentType,
    this.content,
  });

  final DateTime? fromDate;
  final DateTime? toDate;

  /// One of [RevenueContentType.values], or null for all types.
  final String? contentType;

  /// A single content title (from the loaded report), or null for all.
  final PhRevenueContentRow? content;

  RevenueFilterValues copyWith({
    DateTime? fromDate,
    DateTime? toDate,
    String? contentType,
    bool clearContentType = false,
    PhRevenueContentRow? content,
    bool clearContent = false,
  }) =>
      RevenueFilterValues(
        fromDate: fromDate ?? this.fromDate,
        toDate: toDate ?? this.toDate,
        contentType:
            clearContentType ? null : (contentType ?? this.contentType),
        content: clearContent ? null : (content ?? this.content),
      );

  /// Default range: the current calendar month up to today.
  static RevenueFilterValues defaults(DateTime now) => RevenueFilterValues(
        fromDate: DateTime(now.year, now.month, 1),
        toDate: DateTime(now.year, now.month, now.day),
      );

  @override
  bool operator ==(Object other) =>
      other is RevenueFilterValues &&
      other.fromDate == fromDate &&
      other.toDate == toDate &&
      other.contentType == contentType &&
      other.content?.key == content?.key;

  @override
  int get hashCode => Object.hash(fromDate, toDate, contentType, content?.key);
}

/// What the page currently shows; decides the API (see [_load]).
enum RevenueView {
  /// No content type, no content → by-production-house.
  productionHouse,

  /// A content type selected → by-content-type for that type.
  contentType,

  /// A content selected → that content's row of by-content-type.
  content,
}

/// Loads the logged-in production house's revenue for the Revenue
/// Management page: draft vs applied filters, one request per Apply /
/// Reset / selection, and stale responses discarded.
class RevenueReportController extends ChangeNotifier {
  RevenueReportController({
    ProductionHouseRevenueService? service,
    DateTime Function()? clock,
  })  : service = service ?? ProductionHouseRevenueService(),
        _clock = clock ?? DateTime.now {
    draft = RevenueFilterValues.defaults(_clock());
    applied = draft;
  }

  final ProductionHouseRevenueService service;
  final DateTime Function() _clock;

  late RevenueFilterValues draft;
  late RevenueFilterValues applied;

  bool loading = false;
  String? error;
  RevenueErrorKind? errorKind;

  /// Report of the last by-production-house / by-content-type load.
  ProductionHouseRevenueReport? report;

  /// Result of the last by-content/{contentId} load.
  PhRevenueContentRow? contentDetail;

  /// Titles offered in the Content filter, collected from the loaded
  /// reports (all only ever belong to the session's production house).
  List<PhRevenueContentRow> contentOptions = const [];

  int _request = 0;
  bool _disposed = false;

  DateTime get today => _clock();

  RevenueView get view => viewFor(applied);

  static RevenueView viewFor(RevenueFilterValues f) {
    if (f.content != null) return RevenueView.content;
    if (f.contentType != null) return RevenueView.contentType;
    return RevenueView.productionHouse;
  }

  /// Content options for the draft content type (all when none).
  List<PhRevenueContentRow> optionsFor(String? contentType) => contentType ==
          null
      ? contentOptions
      : contentOptions.where((r) => r.apiContentType == contentType).toList();

  void setDraft(RevenueFilterValues value) {
    // A content that does not match the chosen type is dropped.
    final content = value.content;
    if (content != null &&
        value.contentType != null &&
        content.apiContentType != value.contentType) {
      value = value.copyWith(clearContent: true);
    }
    draft = value;
    _notify();
  }

  /// Returns a validation message, or null when the draft is valid.
  String? validateDraft() {
    final from = draft.fromDate;
    final to = draft.toDate;
    if (from != null && to != null && from.isAfter(to)) {
      return '"From" date must be on or before the "To" date.';
    }
    return null;
  }

  /// First load with the default range. Does nothing if already loaded or
  /// loading (avoids duplicate calls on rebuilds).
  Future<void> initialLoad() async {
    if (loading || report != null || contentDetail != null || error != null) {
      return;
    }
    await _load(applied);
  }

  /// Applies the draft filters: exactly one request. Ignored while a
  /// request is running (the buttons are disabled then as well).
  Future<bool> apply() async {
    if (loading) return false;
    if (validateDraft() != null) return false;
    applied = draft;
    await _load(applied);
    return true;
  }

  /// Restores the default filters and reloads: exactly one request.
  Future<void> reset() async {
    if (loading) return;
    draft = RevenueFilterValues.defaults(_clock());
    applied = draft;
    await _load(applied);
  }

  /// Retries the currently applied filters.
  Future<void> retry() async {
    if (loading) return;
    await _load(applied);
  }

  Future<void> _load(RevenueFilterValues filters) async {
    final request = ++_request;
    loading = true;
    error = null;
    errorKind = null;
    _notify();
    try {
      final content = filters.content;
      if (content != null) {
        // The content's revenue is taken from by-content-type (its own
        // type) or by-production-house — not by-content/{contentId}.
        final type = filters.contentType ?? content.apiContentType;
        final result = await _fetchReport(filters.copyWith(contentType: type));
        if (request != _request) return;
        report = result;
        contentDetail = null;
        for (final row in result.content) {
          if (row.key == content.key) contentDetail = row;
        }
        _collectOptions(result, type);
      } else {
        final result = await _fetchReport(filters);
        if (request != _request) return;
        report = result;
        contentDetail = null;
        _collectOptions(result, filters.contentType);
      }
    } on ProductionHouseRevenueException catch (e) {
      if (request != _request) return;
      report = null;
      contentDetail = null;
      error = e.message;
      errorKind = e.kind;
    } catch (_) {
      if (request != _request) return;
      report = null;
      contentDetail = null;
      error = 'Unable to load the revenue report. Please try again.';
      errorKind = RevenueErrorKind.invalid;
    }
    loading = false;
    _notify();
  }

  /// API mapping:
  /// * no content type → by-production-house (whole production house).
  /// * a content type → by-content-type for that type only.
  Future<ProductionHouseRevenueReport> _fetchReport(RevenueFilterValues f) =>
      f.contentType != null
          ? service.fetchByContentType(
              fromDate: f.fromDate,
              toDate: f.toDate,
              contentType: f.contentType,
            )
          : service.fetchReport(fromDate: f.fromDate, toDate: f.toDate);

  /// An all-types report replaces the options; a single-type report
  /// replaces only that type's options.
  void _collectOptions(ProductionHouseRevenueReport r, String? type) {
    contentOptions = type == null
        ? List.unmodifiable(r.content)
        : List.unmodifiable([
            ...contentOptions.where((o) => o.apiContentType != type),
            ...r.content,
          ]);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
